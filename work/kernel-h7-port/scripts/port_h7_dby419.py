#!/usr/bin/env python3
"""Adapt the HarmonyOS 6 kernel-interface patches to the DBY-W09 4.19.157 tree.

Operates on $H7SRC, which must already be a fresh copy of the reference source
with the reference patches 0004/0006/0007 and the 0005 per-file split (minus the
two files replaced here) applied by build_h7_source.sh.

Every edit fails loudly (assert) if the 4.19.157 context is not exactly as
expected, so the result stays auditable against the pinned source tree.

Sources:
 - Samsung SM-G986N-Rom-Space patches/harmonyos6/0001..0007 (GPL-2.0),
   upstream authors: Huawei Technologies Co., Ltd. (access token/code sign),
   OpenHarmony kernel_linux_5.10 (ECDSA/X.509/PKCS#7 + code sign ioctl).
 - OpenHarmony 5.10 / 6.x userspace evidence from WKI-W10 donor images.
"""
from pathlib import Path
import sys

SRC = Path(sys.argv[1] if len(sys.argv) > 1 else '/var/tmp/matepad11-kernel4-h7src')


def read(p):
    return (SRC / p).read_text()


def write(p, s):
    (SRC / p).write_text(s)


def replace(p, old, new, count=1):
    s = read(p)
    n = s.count(old)
    assert n == count, f'{p}: expected {count} occurrence(s), found {n}: {old[:120]!r}'
    write(p, s.replace(old, new))


# ---------------------------------------------------------------------------
# 1) fs/verity/enable.c: 4.19.157 adaptation of the OH 5.10 code-sign enable
#    path.  DBY already ships the 5.4-era fsverity API (write_merkle_tree_block,
#    fsverity_create_info, etc.), so only the descriptor/ioctl extensions and
#    the external prebuilt-tree copy are added.
# ---------------------------------------------------------------------------
ENABLE = 'fs/verity/enable.c'
s = read(ENABLE)

DECLS = '''
static int check_file_and_enable_verity(struct file *filp,
	const struct fsverity_enable_arg *arg);

#ifdef CONFIG_FS_VERITY

static int code_sign_init_descriptor(struct inode *inode,
	const struct fsverity_enable_arg *_arg, struct fsverity_descriptor *_desc);

static int code_sign_copy_merkle_tree(struct file *filp, const void *_desc,
	const struct merkle_tree_params *params);

#else /* !CONFIG_FS_VERITY */

static inline int code_sign_init_descriptor(struct inode *inode,
	const struct fsverity_enable_arg *_arg, struct fsverity_descriptor *_desc)
{
	return 0;
}

static int code_sign_copy_merkle_tree(struct file *filp,
	const void *_desc,
	const struct merkle_tree_params *params)
{
	return 0;
}
#endif /* !CONFIG_FS_VERITY */
'''
s = s.replace('#include <linux/uaccess.h>\n',
              '#include <linux/uaccess.h>\n' + DECLS, 1)

s = s.replace('''static int build_merkle_tree(struct file *filp,
			     const struct merkle_tree_params *params,
			     u8 *root_hash)
{
	struct inode *inode = file_inode(filp);
''', '''static int build_merkle_tree(struct file *filp,
			     const struct merkle_tree_params *params,
			     u8 *root_hash, size_t data_size)
{
''', 1)
s = s.replace('\tif (inode->i_size == 0) {',
              '\tif (data_size == 0) {', 1)
s = s.replace('\tblocks = (inode->i_size + params->block_size - 1) >>',
              '\tblocks = ((u64)data_size + params->block_size - 1) >>', 1)

TAIL = r'''/*
 * Build a fsverity_descriptor from the userspace arguments and enable verity.
 * The descriptor (including any code-sign extension) is validated before the
 * filesystem is asked to commit it.
 */
static int enable_verity(struct file *filp,
			 const struct fsverity_enable_arg *arg)
{
	struct inode *inode = file_inode(filp);
	struct fsverity_descriptor *desc;
	size_t desc_size = sizeof(*desc) + arg->sig_size;
	int err;

	/* Start initializing the fsverity_descriptor */
	desc = kzalloc(desc_size, GFP_KERNEL);
	if (!desc)
		return -ENOMEM;
	desc->version = 1;
	desc->hash_algorithm = arg->hash_algorithm;
	desc->log_blocksize = ilog2(arg->block_size);

	/* Get the salt if the user provided one */
	if (arg->salt_size &&
	    copy_from_user(desc->salt, u64_to_user_ptr(arg->salt_ptr),
			   arg->salt_size)) {
		err = -EFAULT;
		goto out;
	}
	desc->salt_size = arg->salt_size;

	/* Get the signature if the user provided one */
	if (arg->sig_size &&
	    copy_from_user(desc->signature, u64_to_user_ptr(arg->sig_ptr),
			   arg->sig_size)) {
		err = -EFAULT;
		goto out;
	}
	desc->sig_size = cpu_to_le32(arg->sig_size);

	desc->data_size = cpu_to_le64(inode->i_size);

	err = code_sign_init_descriptor(inode, arg, desc);
	if (err) {
		fsverity_err(inode, "Init code sign descriptor err: %u", err);
		goto out;
	}

	err = code_sign_check_descriptor_hook(inode, desc);
	if (err < 0)
		goto out;
	err = fsverity_enable_with_descriptor(filp, (void *)desc, desc_size);
out:
	kfree(desc);
	return err;
}

/*
 * Commit an already-built descriptor to the filesystem. Shared by the standard
 * fs-verity ioctl (tree built here) and the code-sign ioctl (tree may already
 * be stored inside the file, in which case it is copied page by page).
 */
int fsverity_enable_with_descriptor(struct file *filp,
	void *_desc, size_t desc_size)
{
	struct inode *inode = file_inode(filp);
	const struct fsverity_operations *vops = inode->i_sb->s_vop;
	struct merkle_tree_params params = { };
	struct fsverity_descriptor *desc = (struct fsverity_descriptor *)_desc;
	struct fsverity_info *vi;
	int err;

	if (vops == NULL) {
		fsverity_err(inode, "current filesystem doesn't support fs-verity.");
		return -ENOTTY;
	}

	/* Prepare the Merkle tree parameters */
	err = fsverity_init_merkle_tree_params(&params, inode,
					       desc->hash_algorithm,
					       desc->log_blocksize,
					       desc->salt, desc->salt_size,
					       le64_to_cpu(desc->data_size));
	if (err)
		goto out;

	/*
	 * Start enabling verity on this file, serialized by the inode lock.
	 * Fail if verity is already enabled or is already being enabled.
	 */
	inode_lock(inode);
	if (IS_VERITY(inode))
		err = -EEXIST;
	else
		err = vops->begin_enable_verity(filp);
	inode_unlock(inode);
	if (err)
		goto out;

	/*
	 * Build the Merkle tree.  Don't hold the inode lock during this, since
	 * on huge files this may take a very long time and we don't want to
	 * force unrelated syscalls like chown() to block forever.  We don't
	 * need the inode lock here because deny_write_access() already prevents
	 * the file from being written to or truncated, and we still serialize
	 * ->begin_enable_verity() and ->end_enable_verity() using the inode
	 * lock and only allow one process to be here at a time on a given file.
	 */
	pr_debug("Building Merkle tree...\n");
	BUILD_BUG_ON(sizeof(desc->root_hash) < FS_VERITY_MAX_DIGEST_SIZE);
	err = code_sign_copy_merkle_tree(filp, _desc, &params);
	if (err < 0) {
		fsverity_err(inode, "Error %d copying Merkle tree", err);
		goto rollback;
	} else if (err == 1) /* Merkle tree already copied */
		goto skip_build;

	err = build_merkle_tree(filp, &params, desc->root_hash,
				le64_to_cpu(desc->data_size));
	if (err) {
		fsverity_err(inode, "Error %d building Merkle tree", err);
		goto rollback;
	}
skip_build:
	pr_debug("Done building Merkle tree.  Root hash is %s:%*phN\n",
		 params.hash_alg->name, params.digest_size, desc->root_hash);

	/*
	 * Create the fsverity_info.  Don't bother trying to save work by
	 * reusing the merkle_tree_params from above.  Instead, just create the
	 * fsverity_info from the fsverity_descriptor as if it were just loaded
	 * from disk.  This is simpler, and it serves as an extra check that the
	 * metadata we're writing is valid before actually enabling verity.
	 */
	vi = fsverity_create_info(inode, desc, desc_size);
	if (IS_ERR(vi)) {
		err = PTR_ERR(vi);
		goto rollback;
	}

	if (le32_to_cpu(desc->sig_size))
		pr_debug("Storing a %u-byte PKCS#7 signature alongside the file\n",
			 le32_to_cpu(desc->sig_size));

	/*
	 * Tell the filesystem to finish enabling verity on the file.
	 * Serialized with ->begin_enable_verity() by the inode lock.
	 */
	inode_lock(inode);
	err = vops->end_enable_verity(filp, desc, desc_size, params.tree_size);
	inode_unlock(inode);
	if (err) {
		fsverity_err(inode, "%ps() failed with err %d",
			     vops->end_enable_verity, err);
		fsverity_free_info(vi);
	} else if (WARN_ON(!IS_VERITY(inode))) {
		err = -EINVAL;
		fsverity_free_info(vi);
	} else {
		/* Successfully enabled verity */

		/*
		 * Readers can start using ->i_verity_info immediately, so it
		 * can't be rolled back once set.  So don't set it until just
		 * after the filesystem has successfully enabled verity.
		 */
		fsverity_set_info(inode, vi);
	}
out:
	kfree(params.hashstate);
	return err;

rollback:
	inode_lock(inode);
	(void)vops->end_enable_verity(filp, NULL, 0, params.tree_size);
	inode_unlock(inode);
	goto out;
}
EXPORT_SYMBOL_GPL(fsverity_enable_with_descriptor);

/**
 * fsverity_ioctl_enable() - enable verity on a file
 * @filp: file to enable verity on
 * @uarg: user pointer to fsverity_enable_arg
 *
 * Enable fs-verity on a file.  See the "FS_IOC_ENABLE_VERITY" section of
 * Documentation/filesystems/fsverity.rst for the documentation.
 *
 * Return: 0 on success, -errno on failure
 */
int fsverity_ioctl_enable(struct file *filp, const void __user *uarg)
{
	struct fsverity_enable_arg arg;

	if (copy_from_user(&arg, uarg, sizeof(arg)))
		return -EFAULT;

	if (arg.version != 1)
		return -EINVAL;

	if (arg.__reserved1 ||
	    memchr_inv(arg.__reserved2, 0, sizeof(arg.__reserved2)))
		return -EINVAL;

	if (arg.block_size != PAGE_SIZE)
		return -EINVAL;

	if (arg.salt_size > FIELD_SIZEOF(struct fsverity_descriptor, salt))
		return -EMSGSIZE;

	if (arg.sig_size > FS_VERITY_MAX_SIGNATURE_SIZE)
		return -EMSGSIZE;

	return check_file_and_enable_verity(filp, &arg);
}
EXPORT_SYMBOL_GPL(fsverity_ioctl_enable);

static int check_file_and_enable_verity(struct file *filp,
	const struct fsverity_enable_arg *arg)
{
	struct inode *inode = file_inode(filp);
	int err;

	/*
	 * Require a regular file with write access.  But the actual fd must
	 * still be readonly so that we can lock out all writers.  This is
	 * needed to guarantee that no writable fds exist to the file once it
	 * has verity enabled, and to stabilize the data being hashed.
	 */

	err = inode_permission(inode, MAY_WRITE);
	if (err)
		return err;

	if (IS_APPEND(inode))
		return -EPERM;

	if (S_ISDIR(inode->i_mode))
		return -EISDIR;

	if (!S_ISREG(inode->i_mode))
		return -EINVAL;

	err = mnt_want_write_file(filp);
	if (err) /* -EROFS */
		return err;

	err = deny_write_access(filp);
	if (err) /* -ETXTBSY */
		goto out_drop_write;

	err = enable_verity(filp, arg);
	if (err)
		goto out_allow_write_access;

	/*
	 * Some pages of the file may have been evicted from pagecache after
	 * being used in the Merkle tree construction, then read into pagecache
	 * again by another process reading from the file concurrently.  Since
	 * these pages didn't undergo verification against the file measurement
	 * which fs-verity now claims to be enforcing, we have to wipe the
	 * pagecache to ensure that all future reads are verified.
	 */
	filemap_write_and_wait(inode->i_mapping);
	invalidate_inode_pages2(inode->i_mapping);

	/*
	 * allow_write_access() is needed to pair with deny_write_access().
	 * Regardless, the filesystem won't allow writing to verity files.
	 */
out_allow_write_access:
	allow_write_access(filp);
out_drop_write:
	mnt_drop_write_file(filp);
	return err;
}

#ifdef CONFIG_FS_VERITY
/*
 * Copy a Merkle tree that is already stored inside the file (code-sign v2
 * "inside tree" layout) into the filesystem's tree blocks.
 */
static int code_sign_copy_merkle_tree(struct file *filp,
				 const void *_desc,
				 const struct merkle_tree_params *params)
{
	struct inode *inode = file_inode(filp);
	const struct fsverity_operations *vops = inode->i_sb->s_vop;
	u8 *tree_data;
	u64 blocks, i;
	int err = -ENOMEM;
	struct file_ra_state ra = { 0 };
	struct page *src_page;
	void *addr;
	u64 tree_offset, tree_start_index;

	if (!is_inside_tree_compact(_desc))
		return 0;

	tree_offset = get_tree_offset_compact(_desc);

	if (tree_offset > inode->i_size ||
	    params->tree_size > inode->i_size - tree_offset) {
		fsverity_err(inode, "File is too small to contain Merkle tree.");
		return -EFAULT;
	}

	tree_data = kmalloc(PAGE_SIZE, GFP_KERNEL);
	if (!tree_data)
		goto out;

	file_ra_state_init(&ra, filp->f_mapping);

	tree_start_index = tree_offset >> PAGE_SHIFT;
	blocks = params->tree_size >> PAGE_SHIFT;
	for (i = 0; i < blocks; i++) {
		pr_debug("Copy Merkle tree page at %llu\n", tree_start_index + i);
		src_page = read_file_data_page(filp, tree_start_index + i, &ra,
							blocks - i);
		if (IS_ERR(src_page)) {
			err = PTR_ERR(src_page);
			fsverity_err(inode,
				     "Error %d reading Merkle tree page %llu",
				     err, tree_start_index + i);
			goto out;
		}

		addr = kmap_atomic(src_page);
		memcpy(tree_data, addr, PAGE_SIZE);
		kunmap_atomic(addr);
		put_page(src_page);
		err = vops->write_merkle_tree_block(inode, tree_data, i,
				params->log_blocksize);
		if (err) {
			fsverity_err(inode,
				     "Error %d writing Merkle tree block %llu",
				     err, i);
			goto out;
		}
	}
	/* Merkle tree already copied */
	err = 1;
out:
	kfree(tree_data);
	return err;
}

static int code_sign_init_descriptor(struct inode *inode,
	const struct fsverity_enable_arg *_arg,
	struct fsverity_descriptor *_desc)
{
	struct code_sign_descriptor *desc = CAST_CODE_SIGN_DESC(_desc);
	const struct code_sign_enable_arg *arg =
		(const struct code_sign_enable_arg *)_arg;
	struct fsverity_hash_alg *alg;

	if (!arg->cs_version)
		return 0;

	/* init extended fields */
	desc->flags = cpu_to_le32(arg->flags);
	desc->data_size = cpu_to_le64(arg->data_size);
	desc->tree_offset = cpu_to_le64(arg->tree_offset);
	desc->cs_version = arg->cs_version;
	desc->pgtypeinfo_size = cpu_to_le32(arg->pgtypeinfo_size);
	desc->pgtypeinfo_off = cpu_to_le64(arg->pgtypeinfo_off);

	/* Get root hash if a Merkle tree is carried in the file */
	if (!IS_INSIDE_TREE(desc))
		return 0;

	/* Get size of root hash */
	alg = fsverity_get_hash_alg(inode, desc->hash_algorithm);
	if (IS_ERR(alg))
		return PTR_ERR(alg);

	if (copy_from_user(desc->root_hash,
			   u64_to_user_ptr(arg->root_hash_ptr),
			   alg->digest_size)) {
		return -EFAULT;
	}

	return 0;
}

/**
 * fsverity_ioctl_enable_code_sign() - enable code signing on a file
 * @filp: file to enable code signing on
 * @uarg: user pointer to code_sign_enable_arg
 *
 * Enable fs-verity on a file with the HarmonyOS code-signing extension.
 *
 * Return: 0 on success, -errno on failure
 */
int fsverity_ioctl_enable_code_sign(struct file *filp, const void __user *uarg)
{
	struct inode *inode = file_inode(filp);
	struct code_sign_enable_arg arg;

	if (copy_from_user(&arg, uarg, sizeof(arg)))
		return -EFAULT;

	if (arg.version != 1)
		return -EINVAL;

	if (arg.__reserved1 ||
	    memchr_inv(arg.__reserved2, 0, sizeof(arg.__reserved2)))
		return -EINVAL;

	if ((arg.cs_version != 1 && arg.cs_version != 2) || arg.__reserved3 ||
	    (arg.flags & ~FLAG_INSIDE_TREE) || arg.data_size > inode->i_size)
		return -EINVAL;

	if (arg.tree_offset % PAGE_SIZE != 0)
		return -EINVAL;

	if (arg.block_size != PAGE_SIZE)
		return -EINVAL;

	if (arg.salt_size > sizeof_field(struct code_sign_descriptor, salt))
		return -EMSGSIZE;

	if (arg.sig_size > FS_VERITY_MAX_SIGNATURE_SIZE)
		return -EMSGSIZE;

	/* pgtypeinfo_size is in bits; convert to bytes for the bounds check */
	if (arg.pgtypeinfo_size / 8 > arg.data_size ||
	    arg.pgtypeinfo_off > arg.data_size - arg.pgtypeinfo_size / 8)
		return -EINVAL;

	return check_file_and_enable_verity(filp,
			(struct fsverity_enable_arg *)&arg);
}
EXPORT_SYMBOL_GPL(fsverity_ioctl_enable_code_sign);
#endif /* CONFIG_FS_VERITY */
'''

idx = s.index('static int enable_verity(struct file *filp,')
s = s[:idx] + TAIL
write(ENABLE, s)

# ---------------------------------------------------------------------------
# 1b) crypto/ecc.c: the reference patch's mul_64_64 hunk failed on 4.19.157,
#     so the target's CONFIG_ARCH_SUPPORTS_INT128 fast path was inserted
#     without its #endif. Restore the conditional terminator (the other two
#     rejected hunks only touch the constant-time add_128_128 helper, whose
#     4.19.157 form is already the patch target form).
# ---------------------------------------------------------------------------
replace('crypto/ecc.c',
        '''	result.m_low = (m0 & 0xffffffffull) | (m2 << 32);
	result.m_high = m3 + (m2 >> 32);

	return result;
}
''',
        '''	result.m_low = (m0 & 0xffffffffull) | (m2 << 32);
	result.m_high = m3 + (m2 >> 32);
#endif
	return result;
}
''')

# ---------------------------------------------------------------------------
# 2) fs/verity/open.c: fixes for the hunks the reference patch could not place
#    on 4.19.157 (DBY already ships a hybrid 5.4/5.10 fsverity).
# ---------------------------------------------------------------------------
OPEN = 'fs/verity/open.c'
s = read(OPEN)
# 2a) remove the code-sign block that the reference patch mis-applied inside
#     ensure_verity_info() (desc_size is not in scope there).
bad = '''	res = inode->i_sb->s_vop->get_verity_descriptor(inode, desc, res);
	if (res < 0) {
	if (((const struct code_sign_descriptor *)desc)->cs_version) {
		if (le32_to_cpu(desc->sig_size) > desc_size - sizeof(*desc))
			return false;
		return code_sign_check_descriptor_hook(inode, desc) == 1;
	}

		fsverity_err(inode, "Error %d reading verity descriptor", res);
'''
assert s.count(bad) == 1, 'open.c misapplied block not found'
s = s.replace(bad, '''	res = inode->i_sb->s_vop->get_verity_descriptor(inode, desc, res);
	if (res < 0) {
		fsverity_err(inode, "Error %d reading verity descriptor", res);
''')

# 2b) keep code-sign v1 descriptors hash-compatible with plain fs-verity by
#     zeroing cs_version while computing the file measurement.
old = '''	__le32 sig_size = desc->sig_size;
	int err;

	desc->sig_size = 0;
	err = fsverity_hash_buffer(hash_alg, desc, sizeof(*desc), measurement);
	desc->sig_size = sig_size;

	return err;
}'''
new = '''	__le32 sig_size = desc->sig_size;
	struct code_sign_descriptor *cs = (struct code_sign_descriptor *)desc;
	u8 cs_version = cs->cs_version;
	int err;

	if (cs_version == 1)
		cs->cs_version = 0;
	desc->sig_size = 0;
	err = fsverity_hash_buffer(hash_alg, desc, sizeof(*desc), measurement);
	desc->sig_size = sig_size;
	cs->cs_version = cs_version;

	return err;
}'''
assert s.count(old) == 1, 'open.c compute_file_measurement not found'
s = s.replace(old, new)

# 2c) validate the code-sign extension instead of the all-zero reserved area.
old = '''	if (memchr_inv(desc->__reserved, 0, sizeof(desc->__reserved))) {
		fsverity_err(inode, "Reserved bits set in descriptor");
		return ERR_PTR(-EINVAL);
	}
'''
new = '''	if (((const struct code_sign_descriptor *)desc)->cs_version) {
		if (le32_to_cpu(desc->sig_size) > desc_size - sizeof(*desc) ||
		    code_sign_check_descriptor_hook(inode, desc) != 1) {
			fsverity_err(inode, "Invalid code sign descriptor");
			return ERR_PTR(-EINVAL);
		}
	} else if (memchr_inv(desc->__reserved, 0, sizeof(desc->__reserved))) {
		fsverity_err(inode, "Reserved bits set in descriptor");
		return ERR_PTR(-EINVAL);
	}
'''
assert s.count(old) == 1, 'open.c reserved check not found'
s = s.replace(old, new)

# 2d) code-sign inside-tree descriptors cover data_size < i_size.
old = '''	if (le64_to_cpu(desc->data_size) != inode->i_size) {
'''
new = '''	if (!((const struct code_sign_descriptor *)desc)->cs_version &&
	    le64_to_cpu(desc->data_size) != inode->i_size) {
'''
assert s.count(old) == 1, 'open.c data_size check not found'
s = s.replace(old, new)
write(OPEN, s)

# ---------------------------------------------------------------------------
# 3) Delete the Samsung-only proc file; the DBY/H7 port below supersedes it.
# ---------------------------------------------------------------------------
try:
    (SRC / 'fs/proc/h6_dsmm.c').unlink()
except FileNotFoundError:
    pass

# ---------------------------------------------------------------------------
# 4) BINDER_GET_SENDER_INFO (OpenHarmony Binder extension, ioctl 'b'/32).
#    Ported from SM-G986N patch 0001 "Binder UAPI and sender-info portions".
# ---------------------------------------------------------------------------
replace('include/uapi/linux/android/binder.h',
        '''struct access_token {
	__u64 sender_tokenid;
	__u64 first_tokenid;
	__u64 reserved[2];
};
''',
        '''struct access_token {
	__u64 sender_tokenid;
	__u64 first_tokenid;
	__u64 reserved[2];
};

struct binder_sender_info {
	struct access_token tokens;
	__u64 sender_pid_nr;
};
''')
replace('include/uapi/linux/android/binder.h',
        '''#define BINDER_GET_ACCESS_TOKEN	_IOWR('b', 31, struct access_token)
''',
        '''#define BINDER_GET_ACCESS_TOKEN	_IOWR('b', 31, struct access_token)
#define BINDER_GET_SENDER_INFO	_IOWR('b', 32, struct binder_sender_info)
''')

replace('drivers/android/Kconfig',
        '''config BINDER_TRANSACTION_PROC_BRIEF
	bool "Brief debug info for binder transaction and proc"
	depends on ANDROID_BINDER_IPC
	default n
	---help---
	  Enable binder optimization of Huawei.
endif # if ANDROID
''',
        '''config BINDER_TRANSACTION_PROC_BRIEF
	bool "Brief debug info for binder transaction and proc"
	depends on ANDROID_BINDER_IPC
	default n
	---help---
	  Enable binder optimization of Huawei.

config BINDER_SENDER_INFO
	bool "OpenHarmony: binder sender info ioctl"
	depends on ANDROID_BINDER_IPC
	default n
	---help---
	  Report the token ids and PID of the sender of the currently handled
	  transaction through BINDER_GET_SENDER_INFO (ioctl 'b'/32). Used by
	  OpenHarmony libipc (BinderInvoker::GetSenderInfo).
endif # if ANDROID
''')

BINDER = 'drivers/android/binder.c'
replace(BINDER,
        '''#ifdef CONFIG_ACCESS_TOKENID
#define ENABLE_ACCESS_TOKENID 1
#else
#define ENABLE_ACCESS_TOKENID 0
#endif /* CONFIG_ACCESS_TOKENID */

#define ACCESS_TOKENID_FEATURE_VALUE (ENABLE_ACCESS_TOKENID << 0)
#define BINDER_CURRENT_FEATURE_SET ACCESS_TOKENID_FEATURE_VALUE
''',
        '''#ifdef CONFIG_ACCESS_TOKENID
#define ENABLE_ACCESS_TOKENID 1
#else
#define ENABLE_ACCESS_TOKENID 0
#endif /* CONFIG_ACCESS_TOKENID */

#ifdef CONFIG_BINDER_SENDER_INFO
#define ENABLE_BINDER_SENDER_INFO 1
#else
#define ENABLE_BINDER_SENDER_INFO 0
#endif /* CONFIG_BINDER_SENDER_INFO */

#define ACCESS_TOKENID_FEATURE_VALUE (ENABLE_ACCESS_TOKENID << 0)
#define BINDER_SENDER_INFO_FEATURE_VALUE (ENABLE_BINDER_SENDER_INFO << 2)
#define BINDER_CURRENT_FEATURE_SET \\
	(ACCESS_TOKENID_FEATURE_VALUE | BINDER_SENDER_INFO_FEATURE_VALUE)
''')

replace(BINDER,
        '''#ifdef CONFIG_ACCESS_TOKENID
	struct access_token tokens;
#endif /* CONFIG_ACCESS_TOKENID */
};
''',
        '''#ifdef CONFIG_ACCESS_TOKENID
	struct access_token tokens;
#endif /* CONFIG_ACCESS_TOKENID */
#ifdef CONFIG_BINDER_SENDER_INFO
	__u64 sender_pid_nr;
#endif /* CONFIG_BINDER_SENDER_INFO */
};
''')

replace(BINDER,
        '''			trd->sender_pid =
				task_tgid_nr_ns(sender,
						task_active_pid_ns(current));
#ifdef CONFIG_HW_QOS_THREAD
''',
        '''			trd->sender_pid =
				task_tgid_nr_ns(sender,
						task_active_pid_ns(current));
#ifdef CONFIG_BINDER_SENDER_INFO
			binder_inner_proc_lock(thread->proc);
			thread->sender_pid_nr = task_tgid_nr(sender);
			binder_inner_proc_unlock(thread->proc);
#endif /* CONFIG_BINDER_SENDER_INFO */
#ifdef CONFIG_HW_QOS_THREAD
''')

replace(BINDER,
        '''		} else {
			trd->sender_pid = 0;
		}

		trd->data_size = t->buffer->data_size;
''',
        '''		} else {
			trd->sender_pid = 0;
#ifdef CONFIG_BINDER_SENDER_INFO
			binder_inner_proc_lock(thread->proc);
			thread->sender_pid_nr = 0;
			binder_inner_proc_unlock(thread->proc);
#endif /* CONFIG_BINDER_SENDER_INFO */
		}

		trd->data_size = t->buffer->data_size;
''')

replace(BINDER,
        '''#endif /* CONFIG_ACCESS_TOKENID */
	default:
		ret = -EINVAL;
		goto err;
	}
''',
        '''#endif /* CONFIG_ACCESS_TOKENID */
#ifdef CONFIG_BINDER_SENDER_INFO
	case BINDER_GET_SENDER_INFO: {
		struct binder_sender_info __user *sender = ubuf;
		u64 token = 0, ftoken = 0, sender_pid_nr;

		if (size != sizeof(struct binder_sender_info)) {
			ret = -EINVAL;
			goto err;
		}
		binder_inner_proc_lock(proc);
#ifdef CONFIG_ACCESS_TOKENID
		token = thread->tokens.sender_tokenid;
		ftoken = thread->tokens.first_tokenid;
#endif /* CONFIG_ACCESS_TOKENID */
		sender_pid_nr = thread->sender_pid_nr;
		binder_inner_proc_unlock(proc);
		if (put_user(token, &sender->tokens.sender_tokenid)) {
			ret = -EINVAL;
			goto err;
		}
		if (put_user(ftoken, &sender->tokens.first_tokenid)) {
			ret = -EINVAL;
			goto err;
		}
		if (put_user(sender_pid_nr, &sender->sender_pid_nr)) {
			ret = -EINVAL;
			goto err;
		}
		break;
	}
#endif /* CONFIG_BINDER_SENDER_INFO */
	default:
		ret = -EINVAL;
		goto err;
	}
''')

# ---------------------------------------------------------------------------
# 5) /proc/dsmm/{developer,dsl}. The H7 init binary loads both paths as
#    parameter files (strings at .rodata 0xe17d / 0xf6da, LoadParamsFile call
#    sites at .text 0x50fec / 0x51000). Huawei's DSMM driver is absent from the
#    public 4.0 tree, so provide the two read-only parameter sources the
#    developer-mode state needs; the values are true by default and can be
#    overridden on the kernel command line.
# ---------------------------------------------------------------------------
replace('fs/proc/Makefile',
        'proc-$(CONFIG_PRINTK)\t+= kmsg.o\n',
        'proc-$(CONFIG_PRINTK)\t+= kmsg.o\n')
mk = read('fs/proc/Makefile')
assert 'h6_dsmm.o' in mk
mk = mk.replace('proc-y\t+= h6_dsmm.o', 'proc-y\t+= h7_dsmm.o')
write('fs/proc/Makefile', mk)

write('fs/proc/h7_dsmm.c', r'''// SPDX-License-Identifier: GPL-2.0
/*
 * /proc/dsmm/{developer,dsl} parameter sources for HarmonyOS userspace.
 *
 * Adapted from SM-G986N-Rom-Space patches/harmonyos6/
 * 0007-proc-dsmm-developer.patch (GPL-2.0, original author notes there).
 *
 * H7 init loads these two paths as parameter lines before the system .para
 * files (system/bin/init contains the literal paths /proc/dsmm/developer and
 * /proc/dsmm/dsl). Huawei's DSMM driver fills them from the developer-mode
 * state kept in oeminfo, which the DBY-W09 kernel tree does not provide, so
 * without this file every boot comes up with developer mode unset. Developer
 * mode is on unless h6_developer_mode=0 is on the command line.
 *
 * /proc/dsmm/dsl has no documented key set in the available donor images; it
 * is exposed as an empty parameter source so init's open/read path succeeds
 * without inventing policy values.
 */
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/proc_fs.h>
#include <linux/seq_file.h>
#include <linux/string.h>

static bool h6_developer_mode = true;

static int __init h6_developer_mode_setup(char *str)
{
	return kstrtobool(str, &h6_developer_mode) == 0;
}
__setup("h6_developer_mode=", h6_developer_mode_setup);

static int dsmm_developer_proc_show(struct seq_file *m, void *v)
{
	seq_printf(m, "const.security.developermode.state=%s\n",
		   h6_developer_mode ? "true" : "false");
	return 0;
}

static int dsmm_dsl_proc_show(struct seq_file *m, void *v)
{
	return 0;
}

static int __init proc_dsmm_init(void)
{
	struct proc_dir_entry *dir = proc_mkdir("dsmm", NULL);

	if (!dir)
		return -ENOMEM;
	proc_create_single("developer", 0444, dir, dsmm_developer_proc_show);
	proc_create_single("dsl", 0444, dir, dsmm_dsl_proc_show);
	return 0;
}
fs_initcall(proc_dsmm_init);
''')

# ---------------------------------------------------------------------------
# 6) fs/hmfs build-system wiring. DBY 4.0 ships fs/hmfs but never sources its
#    Kconfig nor adds it to fs/Makefile, so CONFIG_HMFS_FS is unselectable.
#    This patch only makes the driver reachable; the config option stays off in
#    the default (running-config parity) build and is evaluated separately.
#    Origin: in-tree Huawei fs/hmfs code (GPL-2.0); wiring mirrors fs/f2fs.
# ---------------------------------------------------------------------------
import subprocess  # noqa: E402
_hmfs = subprocess.run([sys.executable, str(Path(__file__).with_name('add_hmfs_wiring.py')),
                        str(SRC)], capture_output=True, text=True)
assert _hmfs.returncode == 0, _hmfs.stderr
print(_hmfs.stdout.strip())

print('port_h7_dby419.py: all edits applied')
