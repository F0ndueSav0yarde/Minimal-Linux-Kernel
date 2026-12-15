modifier_config(){
    config_variables=(
        "CONFIG_BINFMT_ELF"
        "CONFIG_BINFMT_SCRIPT"
        "CONFIG_64BIT"
        "CONFIG_MODULES" 
        "CONFIG_MODULE_UNLOAD" 
        "CONFIG_KALLSYMS" 
        "CONFIG_KALLSYMS_ALL"
        "CONFIG_BLK_DEV_INITRD"
        "CONFIG_RD_GZIP"
        "CONFIG_DEVTMPFS"
        "CONFIG_PROC_FS"
        "CONFIG_SYSFS"
        "CONFIG_SERIAL_8250"
        "CONFIG_SERIAL_8250_CONSOLE"
        "CONFIG_64BIT"
        "CONFIG_X86_64"
        "CONFIG_BLK_DEV_INITRD"
        "CONFIG_RD_GZIP"
        "CONFIG_TTY"
        "CONFIG_SERIAL_8250"
        "CONFIG_SERIAL_8250_CONSOLE"
        "CONFIG_PRINTK"
        "CONFIG_BINFMT_ELF"
        "CONFIG_PROC_FS"
        "CONFIG_SYSFS"
        "CONFIG_DEVTMPFS"
        "CONFIG_NET"
        "CONFIG_INET"
        "CONFIG_PACKET"
        "CONFIG_UNIX"
        "CONFIG_PCI"
        "CONFIG_NETDEVICES"
        "CONFIG_ETHERNET"
        "CONFIG_NET_VENDOR_INTEL"
        "CONFIG_E1000"
        "CONFIG_MULTIUSER"
    )

    for config_var in "${config_variables[@]}"; do
        if grep -qE "^# ${config_var} is not set$|^${config_var}=" .config; then
            sed -i -E "s|^# ${config_var} is not set$|${config_var}=y|; s|^${config_var}=.*|${config_var}=y|" .config
        else
            echo "${config_var}=y" >> .config
        fi
    done
}

verifier_existence_commandes(){
    REQUIRED_CMDS=(gum make git qemu-system-x86_64 wget)
    MISSING_CMDS=()

    for cmd in "${REQUIRED_CMDS[@]}"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            MISSING_CMDS+=("$cmd")
        fi
    done

    if [ "${#MISSING_CMDS[@]}" -gt 0 ]; then
        if command -v gum >/dev/null 2>&1; then
            gum style --foreground 196 --bold "[ KO ] Commandes manquantes à installer :"
            gum style --foreground 214 "  ${MISSING_CMDS[*]}"
        else
            echo "[ KO ] Commandes manquantes à installer :" >&2
            echo "  ${MISSING_CMDS[*]}" >&2
        fi
        exit 1
    fi
}

cloner_repo_linux(){
    if gum spin --spinner dot --show-error --title "Clonage du dépôt torvalds/linux.git..." -- git clone --quiet --depth 1 https://github.com/torvalds/linux.git; then
        gum style --foreground 46 --bold "[ OK ] Dépôt torvalds/linux.git cloné"
    else
        gum style --foreground 196 --bold "[ KO ] Échec du clonage de torvalds/linux.git"
        exit 1
    fi
}

generer_config_minimale_kernel(){
    if gum spin --spinner dot --show-error --title "Génération de la configuration minimale du kernel..." -- bash -c 'make -s tinyconfig && modifier_config && make -s olddefconfig'; then
        gum style --foreground 46 --bold "[ OK ] Configuration minimale du kernel générée dans linux/.config"
    else
        gum style --foreground 196 --bold "[ KO ] Échec de la génération de la configuration minimale du kernel"
        exit 1
    fi
}

compiler_kernel(){
    if gum spin --spinner dot --show-error --title "Compilation du kernel..." -- make -j$(nproc); then
        gum style --foreground 46 --bold "[ OK ] Kernel compilé"
    else
        gum style --foreground 196 --bold "[ KO ] Échec de la compilation du kernel"
        exit 1
    fi
}

recuperation_busybox(){
    if gum spin --spinner dot --show-error --title "Récupération du binaire busybox..." -- wget https://busybox.net/downloads/binaries/1.21.1/busybox-x86_64; then
        gum style --foreground 46 --bold "[ OK ] Binaire busybox récupéré"
    else
        gum style --foreground 196 --bold "[ KO ] Échec de la récupération du binaire busybox"
        exit 1
    fi
}

fonction_générer_initramfs() {
    set -euo pipefail

    mkdir -p initramfs/{bin,sbin,etc,proc,sys,dev,tmp,root}
    mv busybox-x86_64 busybox
    cp busybox initramfs/bin/
    chmod +x initramfs/bin/busybox

    find initramfs/bin initramfs/sbin -type l -delete

    (
        cd initramfs/bin
        apps=$(./busybox --list)
        for app in $apps; do
            [ "$app" = "busybox" ] || ln -sf busybox "$app"
        done
    )

    echo "root:x:0:0:root:/root:/bin/sh" > initramfs/etc/passwd
    echo "root:x:0:" > initramfs/etc/group
    echo "tinylinux" > initramfs/etc/hostname
    echo "nameserver 10.0.2.3" > initramfs/etc/resolv.conf

    cat << 'EOF' > initramfs/init
#!/bin/busybox sh

export PATH=/bin:/sbin:/usr/bin:/usr/sbin

mkdir -p /proc /sys /dev
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev

dmesg -n 1

hostname -F /etc/hostname
ifconfig lo 127.0.0.1 up
ifconfig eth0 10.0.2.15 netmask 255.255.255.0 up
route add default gw 10.0.2.2

echo "=========================="
echo " Linux tinyconfig démarré"
echo "=========================="

setsid cttyhack sh

echo "Bye !"
reboot -f
EOF

    chmod +x initramfs/init &&
    (
    cd initramfs &&
    find . -print0 | cpio --null -ov --format=newc | gzip -9 > ../initramfs.cpio.gz
    )
}

generer_initramfs(){
    if gum spin --spinner dot --show-error --title "Génération de l'initramfs..." -- bash -c 'fonction_générer_initramfs'; then
    gum style --foreground 46 --bold "[ OK ] linux/initramfs.cpio.gz généré"
else
    gum style --foreground 196 --bold "[ KO ] Échec de la génération de l'initramfs"
    exit 1
fi
}

export -f modifier_config
export -f fonction_générer_initramfs

verifier_existence_commandes &&
cloner_repo_linux &&
cd linux &&
generer_config_minimale_kernel &&
compiler_kernel &&
recuperation_busybox &&
generer_initramfs &&
cd .. &&
printf "\n" && 
gum style --border rounded --padding "0 1" --foreground 46 "Kernel Linux minimal prêt !" &&
printf "\n" &&
gum style --foreground 245 "Vous pouvez lancer la commande suivante :" &&
printf "\n" &&
gum style --foreground 245 "qemu-system-x86_64 -kernel linux/arch/x86/boot/bzImage -initrd linux/initramfs.cpio.gz -m 512M -append \"console=ttyS0 rdinit=/init quiet\" -chardev stdio,id=s0,signal=off -serial chardev:s0 -monitor none -display none -no-reboot"
