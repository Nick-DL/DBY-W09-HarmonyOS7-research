import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
for file in (root/'work/diagnostic-root/lib64').glob('*'):
 text=subprocess.run(['llvm-readelf','--dyn-syms',str(file)],capture_output=True,text=True).stdout
 for line in text.splitlines():
  if ' UND ' not in line and any(s in line for s in ('InitParamWorkSpace','SystemWriteParam','InitParamService','StartParamService','SystemReadParam')):print(file.name,line.strip())
