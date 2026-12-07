#!/bin/bash

# ============================================================
# ARCH LINUX COMPLETE SETUP SCRIPT
# ============================================================
# Script này cài đặt đầy đủ Arch Linux với GUI, Git, Nano
# và tất cả các công cụ cần thiết
# ============================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Configuration
START_CHARGE=55
STOP_CHARGE=85
LOG_RETENTION=30
CLEANUP_HOUR=3

# ============================================================
# UTILITY FUNCTIONS
# ============================================================

print_header() {
    echo -e "${CYAN}========================================${NC}"
    echo -e "${GREEN}  $1${NC}"
    echo -e "${CYAN}========================================${NC}"
}

print_step() {
    echo -e "\n${BLUE}▶ $1${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

get_current_user() {
    local user=$(logname 2>/dev/null || echo $SUDO_USER 2>/dev/null || echo $USER)
    echo "$user"
}

check_distro() {
    if ! grep -q "ID=arch" /etc/os-release 2>/dev/null; then
        print_error "This script only runs on Arch Linux!"
        exit 1
    fi
    print_success "Distro: Arch Linux"
}

check_internet() {
    print_step "Checking internet connection..."
    if ! ping -c 3 archlinux.org >/dev/null 2>&1; then
        print_error "No internet connection!"
        exit 1
    fi
    print_success "Internet connection OK"
}

check_disk_space() {
    print_step "Checking disk space..."
    local available=$(df -BG / | awk 'NR==2 {print $4}' | sed 's/G//')
    if [ "$available" -lt 15 ]; then
        print_error "Disk space < 15GB ($available GB)!"
        exit 1
    fi
    print_success "Disk space: $available GB (sufficient)"
}

backup_config() {
    print_step "Backing up configuration..."
    local backup_dir="/root/backup_$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$backup_dir"
    
    [ -f /etc/lightdm/lightdm.conf ] && cp /etc/lightdm/lightdm.conf "$backup_dir/" 2>/dev/null
    [ -f /etc/mkinitcpio.conf ] && cp /etc/mkinitcpio.conf "$backup_dir/" 2>/dev/null
    [ -f /etc/tlp.conf ] && cp /etc/tlp.conf "$backup_dir/" 2>/dev/null
    [ -f /etc/resolv.conf ] && cp /etc/resolv.conf "$backup_dir/" 2>/dev/null
    [ -f /etc/default/grub ] && cp /etc/default/grub "$backup_dir/" 2>/dev/null
    
    print_success "Backup saved at: $backup_dir"
}

# ============================================================
# 1. INSTALL GIT
# ============================================================

install_git() {
    print_header "INSTALLING GIT"
    
    print_step "Installing Git..."
    pacman -S --noconfirm git
    
    git config --global core.editor nano 2>/dev/null || true
    git config --global color.ui true 2>/dev/null || true
    
    cat > /usr/local/bin/git-clone-and-setup << 'ENDGITCLONE'
#!/bin/bash
if [ -z "$1" ]; then
    echo "Usage: git-clone-and-setup <github_url> [target_dir]"
    exit 1
fi

REPO_URL="$1"
TARGET_DIR="${2:-./${REPO_URL##*/}}"
TARGET_DIR="${TARGET_DIR%.git}"

echo "Cloning repository..."
git clone "$REPO_URL" "$TARGET_DIR"
echo "Repository cloned to: $TARGET_DIR"
ENDGITCLONE

    chmod +x /usr/local/bin/git-clone-and-setup
    print_success "Git installed and configured"
}

# ============================================================
# 2. INSTALL NANO
# ============================================================

install_nano() {
    print_header "INSTALLING NANO"
    
    print_step "Installing Nano..."
    pacman -S --noconfirm nano
    
    cat > /etc/nanorc << 'ENDNANORC'
set smooth
set autoindent
set linenumbers
set backup
set backupdir "~/.nano_backups"
set tabsize 4
set tabstospaces
include "/usr/share/nano/*.nanorc"
ENDNANORC

    mkdir -p /root/.nano_backups
    cp /etc/nanorc /etc/skel/.nanorc 2>/dev/null || true
    mkdir -p /etc/skel/.nano_backups 2>/dev/null || true
    
    print_success "Nano installed and configured"
}

# ============================================================
# 3. INSTALL SYSTEM UPDATE TOOLS
# ============================================================

setup_system_update() {
    print_header "SETTING UP SYSTEM UPDATE TOOLS"
    
    cat > /usr/local/bin/system-update << 'ENDSYSTEMUPDATE'
#!/bin/bash

echo "Updating system..."
sudo pacman -Sy --noconfirm
sudo pacman -Syu --noconfirm

if command -v yay &> /dev/null; then
    echo "Updating AUR packages..."
    yay -Syu --noconfirm
fi

echo "Done!"
ENDSYSTEMUPDATE

    chmod +x /usr/local/bin/system-update
    
    cat > /usr/local/bin/update-system << 'ENDUPDATE'
#!/bin/bash
exec system-update "$@"
ENDUPDATE

    chmod +x /usr/local/bin/update-system
    
    print_success "System update tools created"
}

# ============================================================
# 4. INSTALL SECURITY UPDATES
# ============================================================

setup_auto_security_updates() {
    print_header "AUTOMATIC SECURITY UPDATES"
    
    cat > /usr/local/bin/security-update << 'ENDSCRIPT'
#!/bin/bash
LOG_FILE="/var/log/security-updates.log"
DATE=$(date '+%Y-%m-%d %H:%M:%S')

echo "[$DATE] Security update started" >> "$LOG_FILE"
pacman -Sy --noconfirm 2>&1 | tee -a "$LOG_FILE"
pacman -Syu --noconfirm 2>&1 | tee -a "$LOG_FILE"
echo "[$DATE] Security update completed" >> "$LOG_FILE"
ENDSCRIPT

    chmod +x /usr/local/bin/security-update

    cat > /etc/systemd/system/security-update.service << 'ENDSERVICE'
[Unit]
Description=Security Update Service
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/security-update

[Install]
WantedBy=multi-user.target
ENDSERVICE

    cat > /etc/systemd/system/security-update.timer << 'ENDTIMER'
[Unit]
Description=Security Update Timer
Requires=security-update.service

[Timer]
OnCalendar=daily
Persistent=true

[Install]
WantedBy=timers.target
ENDTIMER

    systemctl daemon-reload
    systemctl enable security-update.timer
    systemctl start security-update.timer

    print_success "Security updates configured"
}

# ============================================================
# 5. INSTALL FONTS
# ============================================================

install_fonts() {
    print_header "INSTALLING PROFESSIONAL FONTS"
    
    print_step "Installing fonts..."
    pacman -S --noconfirm \
        ttf-dejavu ttf-liberation ttf-roboto ttf-roboto-mono \
        ttf-ubuntu-font-family ttf-fira-code ttf-fira-mono \
        adobe-source-code-pro-fonts adobe-source-sans-pro-fonts \
        adobe-source-serif-pro-fonts noto-fonts noto-fonts-emoji \
        noto-fonts-cjk ttf-caladea ttf-carlito ttf-nerd-fonts-symbols
    
    fc-cache -fv
    print_success "Fonts installed"
}

# ============================================================
# 6. CUSTOMIZE GRUB
# ============================================================

customize_grub() {
    print_header "GRUB BOOTLOADER CUSTOMIZATION"
    
    if ! command -v grub-mkconfig &> /dev/null; then
        print_step "Installing GRUB..."
        pacman -S --noconfirm grub efibootmgr 2>/dev/null || pacman -S --noconfirm grub
    fi
    
    cp /etc/default/grub /etc/default/grub.bak 2>/dev/null || true
    
    cat > /etc/default/grub << 'ENDGRUB'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_TIMEOUT_STYLE=menu
GRUB_DISTRIBUTOR="Arch Linux"
GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet splash"
GRUB_CMDLINE_LINUX=""
GRUB_TERMINAL_OUTPUT=gfxterm
GRUB_GFXMODE=auto
ENDGRUB

    grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || true
    print_success "GRUB configured"
}

# ============================================================
# 7. WIFI MANAGEMENT
# ============================================================

setup_wifi_management() {
    print_header "WIFI MANAGEMENT SETUP"
    
    pacman -S --noconfirm network-manager-applet nm-connection-editor \
        wpa_supplicant iw iwd 2>/dev/null || true
    
    systemctl enable NetworkManager 2>/dev/null || true
    systemctl start NetworkManager 2>/dev/null || true
    
    cat > /usr/local/bin/wifi << 'ENDWIFI'
#!/bin/bash
if [ "$1" = "gui" ]; then
    nm-connection-editor
elif [ "$1" = "tui" ]; then
    nmtui
elif [ "$1" = "list" ]; then
    nmcli dev wifi list
elif [ "$1" = "connect" ]; then
    shift
    nmcli dev wifi connect "$@"
elif [ -z "$1" ]; then
    nmcli dev wifi list | head -20
else
    echo "Usage: wifi {gui|tui|list|connect SSID}"
fi
ENDWIFI

    chmod +x /usr/local/bin/wifi
    print_success "WiFi Manager configured"
}

# ============================================================
# 8. DNS CONFIGURATION
# ============================================================

configure_dns() {
    print_header "DNS CONFIGURATION"
    
    cp /etc/resolv.conf /etc/resolv.conf.bak 2>/dev/null || true
    
    cat > /etc/resolv.conf << 'ENDDNS'
nameserver 1.1.1.1
nameserver 1.0.0.1
nameserver 8.8.8.8
nameserver 8.8.4.4
options edns0
ENDDNS
    
    pacman -S --noconfirm dnsutils bind-tools 2>/dev/null || true
    
    cat > /usr/local/bin/dns-test << 'ENDDNSTEST'
#!/bin/bash
echo "===== DNS TEST ====="
echo "1. Cloudflare (1.1.1.1):"
dig @1.1.1.1 archlinux.org +short 2>/dev/null || echo "  No connection"
echo ""
echo "2. Google (8.8.8.8):"
dig @8.8.8.8 archlinux.org +short 2>/dev/null || echo "  No connection"
ENDDNSTEST

    chmod +x /usr/local/bin/dns-test
    print_success "DNS configured"
}

# ============================================================
# 9. INSTALL XFCE4 DESKTOP ENVIRONMENT
# ============================================================

install_desktop_environment() {
    print_header "INSTALLING XFCE4 DESKTOP ENVIRONMENT"
    
    print_step "1. Installing X Server..."
    pacman -S --noconfirm xorg-server xorg-xinit xorg-xrandr mesa 2>/dev/null || true

    print_step "2. Installing Xfce4..."
    pacman -S --noconfirm xfce4 xfce4-goodies 2>/dev/null || true

    print_step "3. Installing LightDM..."
    pacman -S --noconfirm lightdm lightdm-gtk-greeter 2>/dev/null || true
    
    mkdir -p /etc/lightdm/lightdm-gtk-greeter.conf.d 2>/dev/null || true
    cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/99_theme.conf << 'ENDLIGHTDM'
[greeter]
theme-name=Arc-Dark
icon-theme-name=Papirus
font-name=Roboto 11
ENDLIGHTDM
    
    cat > /etc/lightdm/lightdm.conf << 'ENDLIGHTDMCONF'
[Seat:*]
session=xfce
user-session=xfce
greeter-session=lightdm-gtk-greeter
ENDLIGHTDMCONF
    
    systemctl enable lightdm 2>/dev/null || true

    print_step "4. Installing Plymouth..."
    pacman -S --noconfirm plymouth 2>/dev/null || true
    
    mkdir -p /usr/share/plymouth/themes/dark-planet 2>/dev/null || true
    echo "Theme=dark-planet" >> /etc/plymouth/plymouthd.conf 2>/dev/null || true

    print_step "5. Creating .xinitrc..."
    cat > /etc/skel/.xinitrc << 'ENDXINITRC'
#!/bin/bash
exec startxfce4
ENDXINITRC
    chmod +x /etc/skel/.xinitrc

    print_success "Desktop environment installed"
}

# ============================================================
# 10. INSTALL APPLICATIONS
# ============================================================

install_applications() {
    print_header "INSTALLING APPLICATIONS"
    
    print_step "Updating system..."
    pacman -Syu --noconfirm

    print_step "Installing applications..."
    
    pacman -S --noconfirm ibus 2>/dev/null || true
    
    cat > /etc/environment << 'ENDIBUS'
GTK_IM_MODULE=ibus
QT_IM_MODULE=ibus
XMODIFIERS=@im=ibus
ENDIBUS

    pacman -S --noconfirm firefox vlc tailscale openssh bluez bluez-utils blueman \
        tlp tlp-rdw yt-dlp ffmpeg gnome-calculator papirus-icon-theme \
        networkmanager wpa_supplicant wireless_tools logrotate \
        gstreamer gst-plugins-base gst-plugins-good 2>/dev/null || true
    
    systemctl enable tailscaled 2>/dev/null || true
    systemctl start tailscaled 2>/dev/null || true
    
    systemctl enable sshd 2>/dev/null || true
    systemctl start sshd 2>/dev/null || true
    
    systemctl enable bluetooth 2>/dev/null || true
    systemctl start bluetooth 2>/dev/null || true
    
    systemctl enable tlp 2>/dev/null || true
    systemctl start tlp 2>/dev/null || true
    
    mkdir -p /etc/skel/.config/autostart 2>/dev/null || true
    cat > /etc/skel/.config/autostart/ibus.desktop << 'ENDAUTO'
[Desktop Entry]
Type=Application
Name=IBus
Exec=ibus-daemon -drx
Hidden=false
X-GNOME-Autostart-enabled=true
ENDAUTO

    print_success "Applications installed"
}

# ============================================================
# 11. LOG CLEANUP
# ============================================================

setup_log_cleanup() {
    print_header "SETTING UP LOG CLEANUP"
    
    cat > /usr/local/bin/log-cleanup.sh << 'ENDCLEANUP'
#!/bin/bash
LOG_DIR="/var/log"
RETENTION_DAYS=30

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting log cleanup" >> "$LOG_DIR/cleanup.log"

find "$LOG_DIR" -name "*.log" -type f -mtime +$RETENTION_DAYS -delete 2>/dev/null
find "$LOG_DIR" -name "*.log.*" -type f -mtime +$RETENTION_DAYS -delete 2>/dev/null
find "$LOG_DIR" -name "*.log" -type f -empty -delete 2>/dev/null

if command -v logrotate &>/dev/null; then
    logrotate -f /etc/logrotate.conf 2>/dev/null
fi

if command -v journalctl &>/dev/null; then
    journalctl --vacuum-time=${RETENTION_DAYS}d 2>/dev/null
    journalctl --vacuum-size=500M 2>/dev/null
fi

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Log cleanup completed" >> "$LOG_DIR/cleanup.log"
ENDCLEANUP

    chmod +x /usr/local/bin/log-cleanup.sh

    cat > /etc/systemd/system/log-cleanup.service << 'ENDSERVICE'
[Unit]
Description=Log Cleanup Service
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/log-cleanup.sh

[Install]
WantedBy=multi-user.target
ENDSERVICE

    cat > /etc/systemd/system/log-cleanup.timer << ENDTIMER
[Unit]
Description=Log Cleanup Timer
Requires=log-cleanup.service

[Timer]
OnCalendar=*-*-* ${CLEANUP_HOUR}:00:00
Persistent=true

[Install]
WantedBy=timers.target
ENDTIMER

    systemctl daemon-reload
    systemctl enable log-cleanup.timer
    systemctl start log-cleanup.timer

    print_success "Log cleanup configured"
}

# ============================================================
# 12. SYSTEM TOOLS
# ============================================================

create_system_tools() {
    print_header "CREATING SYSTEM TOOLS"
    
    cat > /usr/local/bin/check-status << 'ENDTOOL'
#!/bin/bash
echo "===== SERVICE STATUS ====="
echo "LightDM: $(systemctl is-active lightdm 2>/dev/null || echo 'inactive')"
echo "Tailscale: $(systemctl is-active tailscaled 2>/dev/null || echo 'inactive')"
echo "SSH: $(systemctl is-active sshd 2>/dev/null || echo 'inactive')"
echo "Bluetooth: $(systemctl is-active bluetooth 2>/dev/null || echo 'inactive')"
echo "TLP: $(systemctl is-active tlp 2>/dev/null || echo 'inactive')"
echo "NetworkManager: $(systemctl is-active NetworkManager 2>/dev/null || echo 'inactive')"
echo ""
echo "===== DISK USAGE ====="
du -sh /var/log 2>/dev/null
echo ""
echo "===== INSTALLED APPS ====="
command -v firefox &>/dev/null && echo "✓ Firefox" || echo "✗ Firefox"
command -v vlc &>/dev/null && echo "✓ VLC" || echo "✗ VLC"
command -v gnome-calculator &>/dev/null && echo "✓ Calculator" || echo "✗ Calculator"
command -v startxfce4 &>/dev/null && echo "✓ Xfce4" || echo "✗ Xfce4"
command -v nano &>/dev/null && echo "✓ Nano" || echo "✗ Nano"
command -v git &>/dev/null && echo "✓ Git" || echo "✗ Git"
ENDTOOL

    chmod +x /usr/local/bin/check-status
    print_success "System tools created"
}

# ============================================================
# SUMMARY
# ============================================================

show_summary() {
    print_header "INSTALLATION COMPLETED!"
    
    echo -e "${GREEN}✓ Installed:${NC}"
    echo "  • Git (Version Control)"
    echo "  • Nano (Text Editor)"
    echo "  • Xfce4 (Desktop Environment)"
    echo "  • LightDM (Display Manager)"
    echo "  • Firefox, VLC, Calculator"
    echo "  • Tailscale, SSH, Bluetooth"
    echo "  • TLP, yt-dlp, ffmpeg"
    echo "  • Professional Fonts"
    
    echo -e "\n${GREEN}✓ Tools:${NC}"
    echo "  • system-update / update-system"
    echo "  • check-status"
    echo "  • wifi {gui|tui|list|connect}"
    echo "  • dns-test"
    echo "  • nano (text editor)"
    echo "  • git-clone-and-setup <url>"
    
    echo -e "\n${YELLOW}📋 START GUI:${NC}"
    echo "  sudo systemctl start lightdm"
    echo "  or"
    echo "  startxfce4"
    
    echo -e "\n${GREEN}========================================${NC}"
    echo -e "${GREEN}  🚀 SYSTEM FULLY CONFIGURED!${NC}"
    echo -e "${GREEN}========================================${NC}"
}

# ============================================================
# MAIN FUNCTION
# ============================================================

main() {
    if [[ $EUID -ne 0 ]]; then
        print_error "This script must run with root privileges!"
        echo "Usage: sudo $0"
        exit 1
    fi
    
    clear
    print_header "ARCH LINUX COMPLETE SETUP"
    echo -e "${CYAN}Time: $(date '+%H:%M:%S %d/%m/%Y')${NC}"
    
    check_distro
    check_internet
    check_disk_space
    backup_config
    
    echo -e "\n${YELLOW}⚠ Continue with installation?${NC}"
    read -p "Press y/Y to continue: " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_warning "Installation cancelled."
        exit 1
    fi
    
    # Installation steps
    install_git
    install_nano
    setup_system_update
    setup_auto_security_updates
    install_fonts
    customize_grub
    setup_wifi_management
    configure_dns
    install_desktop_environment
    install_applications
    setup_log_cleanup
    create_system_tools
    
    # Summary
    show_summary
}

# Call main function
main "$@"
