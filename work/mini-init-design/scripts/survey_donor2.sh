#!/bin/bash
# second donor survey for mini-init design
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/donor-survey2.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod
echo "############ A. useful tools in system/bin ############"
ls $SYS/system/bin/ | grep -iE 'hidumper|hisysevent|^bm$|^aa$|^ctl$|devattest|hilog|^sh$|toybox|busybox|^id$|^ps$|^cat$|^echo$|^dd$|^df$|^mount$|^kill$|^ls$|^mkdir$|^rm$|^sleep$|^sync$|^free$|^top$' | head -40
echo
echo "############ B. app / launcher in donor ############"
ls $SYS/system/app/ 2>/dev/null | head -20
echo "-- system/app count: $(ls $SYS/system/app/ 2>/dev/null | wc -l)"
find $SYS/system $PROD/system $CHIP -maxdepth 4 \( -iname '*launcher*' -o -iname '*sceneboard*' -o -iname '*systemui*' \) 2>/dev/null | head -20
echo "-- /system/app tree depth:"
find $SYS/system/app -maxdepth 2 2>/dev/null | head -20
echo
echo "############ C. graphic.cfg full ############"
cat $SYS/system/etc/init/graphic.cfg
echo
echo "############ D. bootanimation.cfg ############"
cat $SYS/system/etc/init/bootanimation.cfg 2>/dev/null | head -80
echo
echo "############ E. wms / launcher / sceneboard params ############"
grep -rn -E 'launcher|sceneboard|bootanimation|wms\.' $SYS/system/etc/param/*.para 2>/dev/null | head -40
echo
echo "############ F. jobs referencing bootevent.*.ready conditions ############"
grep -rn -E '"condition".*(bootevent|boot\.completed)' $SYS/system/etc/init/*.cfg $SYS/system/etc/init/*/*.cfg 2>/dev/null | head -60
echo
echo "############ G. jobs with 'start ' cmds in non-condition jobs ############"
python3 - <<'PYEOF'
import json,glob,os
cmds={}
for f in glob.glob('/var/tmp/w10sys/system/etc/init/*.cfg'):
    try: d=json.load(open(f))
    except Exception: continue
    for j in d.get('jobs',[]) or []:
        for c in j.get('cmds',[]) or []:
            cmd=c.split()[0] if c.strip() else ''
            cmds[cmd]=cmds.get(cmd,0)+1
for k,v in sorted(cmds.items(), key=lambda kv:-kv[1]):
    print("%-24s %d" % (k,v))
PYEOF
echo
echo "############ H. hdf display / composer host config in vendor ############"
find $VEN -maxdepth 4 -type d -name '*hdf*' 2>/dev/null | head
find $VEN -maxdepth 5 -type d -name '*display*' 2>/dev/null | head
find $VEN -maxdepth 4 -type f \( -name '*.hcb' -o -name 'hdf_*.cfg' -o -name '*config*' \) -path '*hdf*' 2>/dev/null | head -20
echo "-- hdf server cfg /dev nodes:"
grep -rn -E 'composer|display|gralloc|drm' $VEN/etc/hdfconfig/ 2>/dev/null | head -20
echo
echo "############ I. vendor bin list (graphics/display/camera/audio) ############"
ls $VEN/bin/ 2>/dev/null | head -80
echo
echo "############ J. facade/uhdf dirs ############"
ls -d $VEN/lib64/* 2>/dev/null | grep -iE 'hdf|hdi|composer|display|gralloc|render|drm|fb' | head -40
echo
echo "############ K. firmware dirs ############"
ls $VEN/firmware/ 2>/dev/null | head -30
echo
echo "############ L. sys_prod / chip_prod init + bin ############"
ls $PROD/etc/init/ 2>/dev/null | head -30
ls $CHIP/etc/init/ 2>/dev/null | head -30
echo
echo "############ M. /system/etc/init subdirs (connectivity etc) ############"
find $SYS/system/etc/init -maxdepth 2 -type d 2>/dev/null
echo
echo "############ N. hdfconfig in system ############"
ls $SYS/system/etc/hdfconfig/ 2>/dev/null | head -20
grep -rn -E 'composer|display|gralloc|drm|gpu' $SYS/system/etc/hdfconfig/* 2>/dev/null | head -30
echo
echo "############ O. selinux stub context: libload_policy present ############"
ls -la $SYS/system/lib64/libload_policy.z.so $SYS/system/lib64/init/ 2>/dev/null | head -30
echo
echo "############ P. PID1 init linked libs/size/PT_INTERP ############"
file $SYS/system/bin/init 2>/dev/null || true
readelf -l $SYS/system/bin/init 2>/dev/null | grep -E 'INTERP|Requesting' | head
readelf -d $SYS/system/bin/init 2>/dev/null | grep NEEDED | head -20
echo
echo "############ Q. appspawn / render_service / foundation binaries ############"
ls -la $SYS/system/bin/appspawn $SYS/system/bin/render_service $SYS/system/bin/sa_main $SYS/system/bin/samgr $SYS/system/bin/hdf_devmgr 2>/dev/null
file $SYS/system/bin/appspawn $SYS/system/bin/render_service 2>/dev/null || true
readelf -l $SYS/system/bin/render_service 2>/dev/null | grep -E 'INTERP' | head
echo
echo "############ R. /data defaults / param persist locations ############"
grep -rn 'persist' $SYS/system/etc/param/ohos.para 2>/dev/null | head -20
cat $SYS/system/etc/param/ohos.startup.para 2>/dev/null
echo
echo "############ S. samples: samgr.para, graphic.para, wms.para ############"
for p in samgr.para graphic.para wms.para bms.para appfwk.para ohos.startup.para; do
  echo "--- $p ---"; cat $SYS/system/etc/param/$p 2>/dev/null | head -40
done
echo
echo "############ DONE2 ############"
