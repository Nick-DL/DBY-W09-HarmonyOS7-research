import pathlib, shlex, subprocess
out=pathlib.Path('/var/tmp/matepad11-kernel4-compilecheck')
dest=pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/wki-donor-audit')
line=(out/'drivers/platform/msm/gsi/.gsi.o.cmd').read_text().splitlines()[0].split(' := ',1)[1]
args=shlex.split(line); i=args.index('-c'); args=args[:i]+['-E','-D__GENKSYMS__',args[-1]]
p=subprocess.run(args,cwd=out,capture_output=True); p.check_returncode()
(dest/'gsi-genksyms-input.i').write_bytes(p.stdout)
r=subprocess.run([str(out/'scripts/genksyms/genksyms'),'-w','-D'],input=p.stdout,cwd=out,capture_output=True)
(dest/'gsi-genksyms-crc.txt').write_bytes(r.stdout)
(dest/'gsi-genksyms-diagnostics.txt').write_bytes(r.stderr)
print(r.returncode);print(r.stderr.decode()[-6000:])
