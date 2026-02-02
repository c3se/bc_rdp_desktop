if [[ $XDG_SESSION_TYPE == 'wayland' || $XDG_SESSION_TYPE == 'x11' ]]; then
    module purge
    unset LD_LIBRARY_PATH
    unset EB_GDK_PIXBUF_EXTRA_MODULE_FILES
    if [[  ! -z "${ORIGPATH}" ]]; then
        export PATH=$ORIGPATH
    fi
    if [[  ! -z "${ORIGXDG_DATA_DIRS}" ]]; then
	export XDG_DATA_DIRS=$ORIGXDG_DATA_DIRS
    fi
    has_gpu=$(nvidia-smi &> /dev/null && echo 1 || echo 0)
    if [ "$has_gpu" -eq 1 ]; then
       export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.x86_64.json
       export VK_IMPLICIT_LAYER_PATH=/usr/share/vulkan/implicit_layer.d/
       export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json
       export __EGL_VENDOR_LIBRARY_DIRS=/usr/share/glvnd/egl_vendor.d/
       export GBM_BACKENDS_PATH=/usr/lib64/gbm
       export GBM_BACKEND=nvidia-drm
    fi
fi
