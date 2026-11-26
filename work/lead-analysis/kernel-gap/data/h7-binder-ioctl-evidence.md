# H7 binder ioctl evidence (static disassembly)
file: /var/tmp/w10sys/system/lib64/platformsdk/libipc_single.z.so

- 0xc020621f BINDER_GET_ACCESS_TOKEN (b/31, size 32)
    function: _ZN4OHOS13BinderInvoker11TransactionER30binder_transaction_data_secctx@@1.0
    first mov: .text 7d090
- 0xc0286220 BINDER_GET_SENDER_INFO (b/32, size 40)
    function: _ZN4OHOS13BinderInvoker11TransactionER30binder_transaction_data_secctx@@1.0
    first mov: .text 7d0c4

## DBY 4.19 UAPI binder ioctls (source)

#define BINDER_CURRENT_PROTOCOL_VERSION 7
#define BINDER_CURRENT_PROTOCOL_VERSION 8
#define BINDER_SCHED_DEFAULT_QOS (-1)
#define BINDER_CMD_LOCKOPT_REPORT_SCENE _IOW('b', 111, struct binder_sched_args)
#define BINDER_WRITE_READ		_IOWR('b', 1, struct binder_write_read)
#define BINDER_SET_IDLE_TIMEOUT		_IOW('b', 3, __s64)
#define BINDER_SET_MAX_THREADS		_IOW('b', 5, __u32)
#define BINDER_SET_IDLE_PRIORITY	_IOW('b', 6, __s32)
#define BINDER_SET_CONTEXT_MGR		_IOW('b', 7, __s32)
#define BINDER_THREAD_EXIT		_IOW('b', 8, __s32)
#define BINDER_VERSION			_IOWR('b', 9, struct binder_version)
#define BINDER_GET_NODE_DEBUG_INFO	_IOWR('b', 11, struct binder_node_debug_info)
#define BINDER_GET_NODE_INFO_FOR_REF	_IOWR('b', 12, struct binder_node_info_for_ref)
#define BINDER_SET_CONTEXT_MGR_EXT	_IOW('b', 13, struct flat_binder_object)
#define BINDER_FEATURE_SET	_IOWR('b', 30, struct binder_feature_set)
#define BINDER_GET_ACCESS_TOKEN	_IOWR('b', 31, struct access_token)

## DBY binder Huawei/OpenHarmony feature bits (source)

#define ENABLE_ACCESS_TOKENID 1
#define ENABLE_ACCESS_TOKENID 0
#define ACCESS_TOKENID_FEATURE_VALUE (ENABLE_ACCESS_TOKENID << 0)
#define BINDER_CURRENT_FEATURE_SET ACCESS_TOKENID_FEATURE_VALUE
if (put_user(BINDER_CURRENT_FEATURE_SET, &features->feature_set)) {

## Interpretation

- DBY 4.19 Huawei binder implements BINDER_FEATURE_SET(b/30), BINDER_GET_ACCESS_TOKEN(b/31);
- BINDER_GET_SENDER_INFO(b/32) is NOT implemented by DBY stock kernel;
  the H7 libipc BinderInvoker::GetSenderInfo call therefore returns -EINVAL,
  and the current feature-set bitmask only advertises ACCESS_TOKENID (bit 0).
  Kernel patch 0001 of outputs/kernel-h7-port adds b/32 + feature bit 2.
