# Make temporary xrdp .ini file pointing to right certs etc
export XDG_RUNTIME_DIR=$(mktemp -d)
echo XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR > $HOME/.pam_environment
export RDP_CONFIG_DIR=$(mktemp -d -p $XDG_RUNTIME_DIR)
openssl req -x509 -newkey rsa:4096 -keyout $RDP_CONFIG_DIR/xrdp.key -out $RDP_CONFIG_DIR/xrdp.crt -sha256 -days 3650 -nodes -subj "/C=XX/ST=StateName/L=CityName/O=CompanyName/OU=CompanySectionNameonNameOrHostname"

if [[ $XDG_SESSION_TYPE == "wayland" ]]; then
xrdp_session_type=labwc-vnc
else
xrdp_session_type=Xorg
fi

TMPINI=$(mktemp)
INSTANCENAME=$(head -c 4 /dev/urandom | xxd -p)
echo "$INITEMPLATE" \
  | sed "s%certificate=*.%certificate=$RDP_CONFIG_DIR/xrdp.crt%g" \
  | sed "s%key_file=.*%key_file=$RDP_CONFIG_DIR/xrdp.key%g" \
  | sed "s%#LogFile=.*%LogFile=/dev/stdout%g" \
  | sed "s%instance_name=INSTANCENAME%instance_name=$INSTANCENAME%g" \
  | sed "s%autorun=AUTORUN%autorun=$xrdp_session_type%g" \
  > $TMPINI

# Get xrdp port

# Ensure .xsession is correctly set up.
# dbus-launch is needed for multiple WMs.

ENV_VARS=""

if [[ ! -z "${OMP_NUM_THREADS}" ]]; then
    ENV_VARS="${ENV_VARS} OMP_NUM_THREADS=${OMP_NUM_THREADS}"
fi
if [[ ! -z "${TMPDIR}" ]]; then
    ENV_VARS="${ENV_VARS} TMPDIR=${TMPDIR}"
fi
if [[ ! -z "${SNIC_TMP}" ]]; then
    ENV_VARS="${ENV_VARS} SNIC_TMP=${SNIC_TMP}"
fi
if [[ ! -z "${APPTAINER_CACHEDIR}" ]]; then
    ENV_VARS="${ENV_VARS} APPTAINER_CACHEDIR=${APPTAINER_CACHEDIR}"
fi
if [[ ! -z "${VGL_DISPLAY}" ]]; then
    ENV_VARS="${ENV_VARS} VGL_DISPLAY=${VGL_DISPLAY}"
fi
ORIGPATH=$PATH
ORIGXDG_DATA_DIRS=$XDG_DATA_DIRS

if [[ $XDG_SESSION_TYPE == "wayland" ]]; then 
modulestring="module use \"$MODULEPATH:/apps/Test/fmodules/all\""
loadstring="module load Xfce sway"

module use "$MODULEPATH:/apps/Test/fmodules/all"
module load Xfce sway
else
modulestring="module use \"$MODULEPATH:/apps/Test/fmodules/all\""
loadstring="module load Xfce"

module use "$MODULEPATH:/apps/Test/fmodules/all"
module load Xfce
fi

has_gpu=$(nvidia-smi &> /dev/null && echo 1 || echo 0)
if [ "$has_gpu" -eq 1 ]; then
   ENV_VARS="${ENV_VARS} VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.x86_64.json"
   ENV_VARS="${ENV_VARS} VK_IMPLICIT_LAYER_PATH=/usr/share/vulkan/implicit_layer.d/"
   ENV_VARS="${ENV_VARS} __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json"
   ENV_VARS="${ENV_VARS} __EGL_VENDOR_LIBRARY_DIRS=/usr/share/glvnd/egl_vendor.d/"
   ENV_VARS="${ENV_VARS} GBM_BACKENDS_PATH=/usr/lib64/gbm"
   ENV_VARS="${ENV_VARS} GBM_BACKEND=nvidia-drm"
fi

ENV_VARS="${ENV_VARS} XDG_SESSION_TYPE=$XDG_SESSION_TYPE"
ENV_VARS="${ENV_VARS} XDG_DATA_DIRS=$XDG_DATA_DIRS"
ENV_VARS="${ENV_VARS} LD_LIBRARY_PATH=$LD_LIBRARY_PATH"
ENV_VARS="${ENV_VARS} PATH=$PATH"
ENV_VARS="${ENV_VARS} EB_GDK_PIXBUF_EXTRA_MODULE_FILES=$EB_GDK_PIXBUF_EXTRA_MODULE_FILES"
ENV_VARS="${ENV_VARS} ORIGPATH=$ORIGPATH"
ENV_VARS="${ENV_VARS} ORIGXDG_DATA_DIRS=$ORIGXDG_DATA_DIRS"




runstr="echo 'eval \$(dbus-launch --sh-syntax) && xfce4-session' > $HOME/.xsession"
xfcestr="${ENV_VARS} xfce4-session"
sleepstr1="while [ \$(ps -p \$(pgrep -U \$(id -u) xfce4-session | tail -n1) && echo 0 || echo 1) ]; do sleep 0.1; done; sleep 0.5"
sleepstr2="while [ \$(ps -p \$(pgrep -U \$(id -u) xfdesktop | tail -n1) && echo 0 || echo 1) ]; do sleep 0.1; done; sleep 0.5"
sleepstr3="while [ \$(ps -p \$(pgrep -U \$(id -u) xfce4-panel | tail -n1) && echo 0 || echo 1) ]; do sleep 0.1; done; sleep 0.5"
swaystr="${ENV_VARS} swaybg -i $EBROOTXFCE/share/backgrounds/xfce/xfce-leaves.svg -m fill"
dbusstr="${ENV_VARS} "'eval $('"${ENV_VARS} "'dbus-launch --sh-syntax)'

if [[ $XDG_SESSION_TYPE == "wayland" ]]; then 
cat > $HOME/.xsession << EOF
#$modulestring
#$loadstring
$dbusstr
$xfcestr &
export XFCE_PID=\$!
$sleepstr1
$sleepstr2
$sleepstr3
$runstr && $swaystr &
wait $XFCE_PID
EOF
else
cat > $HOME/.xsession << EOF
$dbusstr
$runstr && $xfcestr
EOF
fi

#cat $HOME/.xsession
chmod 744 $HOME/.xsession
# Run xrdp-sesrun to force initiation of our session to ensure right cgroup.

if [[ $XDG_SESSION_TYPE == "wayland" ]]; then 
DISPLAY=$(xrdp-sesrun -N $INSTANCENAME -t labwc-vnc | grep -oP 'display=\K.*(?= \w)')
else
DISPLAY=$(xrdp-sesrun -N $INSTANCENAME -t Xorg | grep -oP 'display=\K.*(?= \w)')
fi
guacd -l $guacdport -b $(hostname -i) -C $RDP_CONFIG_DIR/xrdp.crt -K $RDP_CONFIG_DIR/xrdp.key -Linfo -f &
# Start xrdp server listening to port in nodaemon mode
xrdp -p $port -c $TMPINI -n&

echo "Display is $DISPLAY"
# start guacd
# CPURANGE=$(taskset -cp $PPID | cut -d':' -f2 | tr -d ' ' | tr '-' ' ')
# LOWER=$(echo $CPURANGE | cut -d' ' -f1) 
# UPPER=$(echo $CPURANGE | cut -d' ' -f2) 
# NUM=$(( 1 + UPPER - LOWER ))
# # number of threads visible to guacd is num_cpus / 2 but no more than 4 and at least 1
# COUNT=$(test $NUM -gt 1 && echo $(( $NUM / 2)) || echo 1)
# COUNT=$(( $COUNT > 8 ? 8 : $COUNT ))
# COUNT=$(( $COUNT < 1 ? 1 : $COUNT ))
# CPURANGE=$(test $COUNT -gt 1 && echo $LOWER-$(( $LOWER + $COUNT - 1)) || echo $LOWER )
# pidwait for display server.


if [[ $XDG_SESSION_TYPE == "wayland" ]]; then 
PID=$(pgrep -f "wayvnc .* /run/xrdp/$(id -u)/xrdp_display_$DISPLAY")
else
PID=$(pgrep -f "/usr/libexec/Xorg $DISPLAY")
fi
echo "wayvnc PID is $PID"
tail --pid "$PID" -f /dev/null & wait $!
