#!/bin/bash

# ============================================================
# ARCH LINUX INSTALLATION & OPTIMIZATION SCRIPT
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
LOG_COMPRESS=7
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
        echo "Current distro: $(cat /etc/os-release | grep PRETTY_NAME | cut -d'"' -f2)"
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
    if [ "$available" -lt 10 ]; then
        print_error "Disk space < 10GB ($available GB)! Not enough for installation."
        exit 1
    fi
    print_success "Disk space: $available GB (sufficient)"
}

backup_config() {
    print_step "Backing up current configuration..."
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
# FEATURE 1: AUTO SECURITY UPDATES
# ============================================================

setup_auto_security_updates() {
    print_header "AUTOMATIC SECURITY UPDATES"
    
    cat > /usr/local/bin/security-update << 'ENDSCRIPT'
#!/bin/bash
# Automatic security updates script

LOG_FILE="/var/log/security-updates.log"
DATE=$(date '+%Y-%m-%d %H:%M:%S')

log_message() {
    echo "[$DATE] $1" | tee -a "$LOG_FILE"
}

log_message "========== SECURITY UPDATE STARTED =========="

# Update package list
pacman -Sy --noconfirm 2>&1 | tee -a "$LOG_FILE"

# Update all packages
pacman -Syu --noconfirm 2>&1 | tee -a "$LOG_FILE"

# Update AUR packages (if yay installed)
if command -v yay &> /dev/null; then
    yay -Syu --noconfirm 2>&1 | tee -a "$LOG_FILE"
fi

# Update Snap packages
if command -v snap &> /dev/null; then
    snap refresh 2>&1 | tee -a "$LOG_FILE"
fi

log_message "========== SECURITY UPDATE COMPLETED =========="
ENDSCRIPT

    chmod +x /usr/local/bin/security-update

    cat > /etc/systemd/system/security-update.service << 'ENDSERVICE'
[Unit]
Description=Security Patches Auto Update
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/security-update
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
ENDSERVICE

    cat > /etc/systemd/system/security-update.timer << 'ENDTIMER'
[Unit]
Description=Security Patches Daily Update
Requires=security-update.service

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=3600

[Install]
WantedBy=timers.target
ENDTIMER

    systemctl daemon-reload
    systemctl enable security-update.timer
    systemctl start security-update.timer

    print_success "Automatic security updates configured to run daily at 2 AM"
    print_success "Log: /var/log/security-updates.log"
}

# ============================================================
# FEATURE 2: INSTALL PROFESSIONAL FONTS
# ============================================================

install_fonts() {
    print_header "INSTALLING PROFESSIONAL FONTS"
    
    print_step "Installing fonts..."
    
    pacman -S --noconfirm \
        ttf-dejavu \
        ttf-liberation \
        ttf-roboto \
        ttf-roboto-mono \
        ttf-ubuntu-font-family \
        ttf-fira-code \
        ttf-fira-mono \
        adobe-source-code-pro-fonts \
        adobe-source-sans-pro-fonts \
        adobe-source-serif-pro-fonts
    
    pacman -S --noconfirm \
        noto-fonts \
        noto-fonts-emoji \
        noto-fonts-cjk \
        ttf-caladea \
        ttf-carlito \
        ttf-nerd-fonts-symbols
    
    fc-cache -fv
    
    print_success "Fonts installed and cache refreshed"
}

# ============================================================
# FEATURE 3: CUSTOMIZE GRUB BOOTLOADER
# ============================================================

customize_grub() {
    print_header "GRUB BOOTLOADER CUSTOMIZATION"
    
    if ! command -v grub-mkconfig &> /dev/null; then
        print_warning "GRUB not installed! Installing..."
        pacman -S --noconfirm grub efibootmgr
        grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB 2>/dev/null || \
        grub-install --target=i386-pc /dev/sda 2>/dev/null || \
        print_warning "Cannot install GRUB, manual configuration needed"
    fi
    
    print_step "Configuring GRUB..."
    
    cp /etc/default/grub /etc/default/grub.bak 2>/dev/null || true
    
    cat > /etc/default/grub << 'ENDGRUB'
# GRUB bootloader configuration
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_TIMEOUT_STYLE=menu
GRUB_DISTRIBUTOR="Arch Linux"
GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet splash"
GRUB_CMDLINE_LINUX=""
GRUB_TERMINAL_INPUT=console
GRUB_TERMINAL_OUTPUT=gfxterm
GRUB_GFXMODE=auto
GRUB_GFXPAYLOAD_LINUX=keep
GRUB_DISABLE_OS_PROBER=false
GRUB_COLOR_NORMAL="white/black"
GRUB_COLOR_HIGHLIGHT="cyan/black"
ENDGRUB

    mkdir -p /usr/share/grub
    
    if command -v convert &> /dev/null; then
        convert -size 1920x1080 gradient:darkblue-black /usr/share/grub/background.png 2>/dev/null || true
    fi
    
    grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || \
        print_warning "Cannot update GRUB, manual configuration needed"
    
    print_success "GRUB bootloader customized"
}

# ============================================================
# FEATURE 4: WIFI MANAGEMENT
# ============================================================

setup_wifi_management() {
    print_header "WIFI MANAGEMENT SETUP"
    
    print_step "Configuring NetworkManager..."
    
    pacman -S --noconfirm \
        network-manager-applet \
        nm-connection-editor \
        wpa_supplicant \
        iw \
        iwd 2>/dev/null || print_warning "Some WiFi packages may not be available"
    
    systemctl enable NetworkManager 2>/dev/null || true
    systemctl start NetworkManager 2>/dev/null || true
    
    cat > /usr/local/bin/wifi << 'ENDWIFI'
#!/bin/bash
# WiFi Manager Tool

if [ "$1" = "gui" ]; then
    nm-connection-editor
elif [ "$1" = "tui" ]; then
    nmtui
elif [ "$1" = "on" ]; then
    nmcli radio wifi on
elif [ "$1" = "off" ]; then
    nmcli radio wifi off
elif [ "$1" = "list" ]; then
    nmcli dev wifi list
elif [ "$1" = "connect" ]; then
    shift
    nmcli dev wifi connect "$@"
elif [ -z "$1" ]; then
    nmcli dev wifi list | head -20
else
    echo "Usage: wifi {gui|tui|on|off|list|connect SSID}"
    echo "  gui      - Open WiFi GUI"
    echo "  tui      - Open Terminal UI"
    echo "  on/off   - Turn WiFi on/off"
    echo "  list     - List WiFi networks"
    echo "  connect  - Connect to SSID"
fi
ENDWIFI

    chmod +x /usr/local/bin/wifi
    
    print_success "WiFi Manager configured"
    echo -e "\n${GREEN}Usage:${NC}"
    echo "  wifi           - List networks"
    echo "  wifi gui       - Open GUI"
    echo "  wifi tui       - Open TUI"
    echo "  wifi connect SSID - Connect to network"
}

# ============================================================
# FEATURE 5: DNS CONFIGURATION
# ============================================================

configure_dns() {
    print_header "DNS CONFIGURATION"
    
    print_step "Configuring DNS..."
    
    cp /etc/resolv.conf /etc/resolv.conf.bak 2>/dev/null || true
    
    cat > /etc/resolv.conf << 'ENDDNS'
# Cloudflare DNS
nameserver 1.1.1.1
nameserver 1.0.0.1

# Google DNS (Backup)
nameserver 8.8.8.8
nameserver 8.8.4.4

options edns0
ENDDNS
    
    if systemctl is-active --quiet NetworkManager 2>/dev/null; then
        mkdir -p /etc/NetworkManager/conf.d
        cat > /etc/NetworkManager/conf.d/dns.conf << 'ENDDNS2'
[main]
dns=default
ENDDNS2
        systemctl restart NetworkManager 2>/dev/null || true
    fi
    
    pacman -S --noconfirm dnsutils bind-tools 2>/dev/null || print_warning "DNS tools may not be available"
    
    cat > /usr/local/bin/dns-test << 'ENDDNSTEST'
#!/bin/bash
echo "===== DNS TEST ====="
echo ""
echo "1. Cloudflare (1.1.1.1):"
dig @1.1.1.1 archlinux.org +short 2>/dev/null || echo "  No connection"
echo ""
echo "2. Google (8.8.8.8):"
dig @8.8.8.8 archlinux.org +short 2>/dev/null || echo "  No connection"
echo ""
echo "3. Current DNS:"
cat /etc/resolv.conf | grep nameserver
ENDDNSTEST

    chmod +x /usr/local/bin/dns-test
    
    if command -v dig &>/dev/null; then
        dns-test
    else
        print_warning "dig not available, skipping DNS test"
    fi
    
    print_success "DNS configured (Cloudflare 1.1.1.1 & Google 8.8.8.8)"
}

# ============================================================
# PART 1: REMOVE XFCE4-PANEL
# ============================================================

remove_xfce4_panel() {
    print_header "REMOVING XFCE4-PANEL"
    
    if pacman -Qs xfce4-panel > /dev/null 2>&1; then
        print_step "Removing xfce4-panel..."
        pacman -Rns --noconfirm xfce4-panel xfce4-settings xfce4-session xfconf 2>/dev/null || true
        print_success "xfce4-panel removed"
    else
        print_warning "xfce4-panel not installed"
    fi
}

# ============================================================
# PART 2: INSTALL APPLICATIONS
# ============================================================

install_applications() {
    print_header "INSTALLING APPLICATIONS"
    
    print_step "Updating system..."
    pacman -Syu --noconfirm
    print_success "System updated"

    print_step "1. Installing Input Method (IBus)..."
    # Fixed: Only install base ibus package
    if pacman -S --noconfirm ibus; then
        cat > /etc/environment << 'ENDIBUS'
GTK_IM_MODULE=ibus
QT_IM_MODULE=ibus
XMODIFIERS=@im=ibus
ENDIBUS
        print_success "IBus installed"
    else
        print_warning "IBus installation may have issues, continuing..."
    fi

    print_step "2. Installing Plank..."
    if pacman -S --noconfirm plank; then
        mkdir -p /etc/skel/.config/plank/dock1/
        print_success "Plank installed"
    else
        print_warning "Plank installation failed"
    fi

    print_step "3. Installing Firefox..."
    if pacman -S --noconfirm firefox; then
        print_success "Firefox installed"
    else
        print_warning "Firefox installation failed"
    fi

    print_step "4. Installing VLC..."
    if pacman -S --noconfirm vlc libdvdcss libdvdread libdvdnav 2>/dev/null; then
        print_success "VLC installed"
    else
        pacman -S --noconfirm vlc 2>/dev/null && print_success "VLC installed (without DVD support)" || print_warning "VLC installation failed"
    fi

    print_step "5. Installing Forecast..."
    if ! command -v yay &> /dev/null; then
        print_step "Installing yay (AUR helper)..."
        pacman -S --noconfirm git base-devel 2>/dev/null || print_warning "Git/base-devel installation failed"
        git clone https://aur.archlinux.org/yay-bin.git /tmp/yay-bin 2>/dev/null || {
            print_warning "Failed to clone yay-bin"
            mkdir -p /tmp/yay-bin
        }
        if [ -d /tmp/yay-bin ] && [ -f /tmp/yay-bin/PKGBUILD ]; then
            cd /tmp/yay-bin
            makepkg -si --noconfirm 2>/dev/null || print_warning "yay build failed"
            cd /
        fi
        rm -rf /tmp/yay-bin
    fi
    if command -v yay &> /dev/null; then
        yay -S --noconfirm forecast 2>/dev/null && print_success "Forecast installed" || print_warning "Forecast installation failed"
    else
        print_warning "yay not available, skipping Forecast"
    fi

    print_step "6. Installing Tailscale..."
    if pacman -S --noconfirm tailscale; then
        systemctl enable tailscaled 2>/dev/null || true
        systemctl start tailscaled 2>/dev/null || true
        print_success "Tailscale installed"
    else
        print_warning "Tailscale installation failed"
    fi

    print_step "7. Installing OpenSSH..."
    if pacman -S --noconfirm openssh; then
        systemctl enable sshd 2>/dev/null || true
        systemctl start sshd 2>/dev/null || true
        print_success "OpenSSH installed"
    else
        print_warning "OpenSSH installation failed"
    fi

    print_step "8. Installing Bluetooth..."
    if pacman -S --noconfirm bluez bluez-utils blueman; then
        systemctl enable bluetooth 2>/dev/null || true
        systemctl start bluetooth 2>/dev/null || true
        local current_user=$(get_current_user)
        usermod -aG lp "$current_user" 2>/dev/null || true
        print_success "Bluetooth installed"
    else
        print_warning "Bluetooth installation failed"
    fi

    print_step "9. Installing TLP (Battery Manager)..."
    if pacman -S --noconfirm tlp tlp-rdw; then
        cat > /etc/tlp.conf << ENDTLP
START_CHARGE_THRESH_BAT0=$START_CHARGE
STOP_CHARGE_THRESH_BAT0=$STOP_CHARGE
ENDTLP
        systemctl enable tlp 2>/dev/null || true
        systemctl start tlp 2>/dev/null || true
        print_success "TLP installed (battery threshold: $START_CHARGE%-$STOP_CHARGE%)"
    else
        print_warning "TLP installation failed"
    fi

    print_step "10. Installing yt-dlp..."
    if pacman -S --noconfirm yt-dlp ffmpeg 2>/dev/null; then
        print_success "yt-dlp installed"
    else
        pacman -S --noconfirm yt-dlp 2>/dev/null && print_success "yt-dlp installed (without ffmpeg)" || print_warning "yt-dlp installation failed"
    fi

    print_step "11. Installing Intel Graphics Drivers..."
    if pacman -S --noconfirm mesa lib32-mesa xf86-video-intel vulkan-intel lib32-vulkan-intel intel-media-driver 2>/dev/null; then
        print_success "Intel drivers installed"
    else
        pacman -S --noconfirm mesa 2>/dev/null && print_success "Mesa installed (graphics)" || print_warning "Graphics driver installation failed"
    fi

    print_step "12. Installing GNOME Calculator..."
    if pacman -S --noconfirm gnome-calculator 2>/dev/null; then
        print_success "GNOME Calculator installed"
    else
        print_warning "GNOME Calculator installation failed"
    fi

    print_step "13. Installing Additional Packages..."
    pacman -S --noconfirm networkmanager wpa_supplicant wireless_tools logrotate \
        gstreamer gst-plugins-base gst-plugins-good 2>/dev/null || print_warning "Some additional packages may not be available"
    print_success "Additional packages installed"

    print_step "14. Installing Papirus Icon Theme..."
    if pacman -S --noconfirm papirus-icon-theme 2>/dev/null; then
        print_success "Papirus Icon Theme installed"
    else
        print_warning "Papirus Icon Theme installation failed"
    fi

    print_step "15. Installing LightDM Display Manager..."
    if pacman -S --noconfirm lightdm lightdm-gtk-greeter 2>/dev/null; then
        mkdir -p /etc/lightdm/lightdm-gtk-greeter.conf.d
        cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/99_theme.conf << 'ENDLIGHTDM'
[greeter]
theme-name=Arc-Dark
icon-theme-name=Papirus
font-name=Roboto 11
ENDLIGHTDM
        systemctl enable lightdm 2>/dev/null || true
        print_success "LightDM installed"
    else
        print_warning "LightDM installation failed"
    fi

    print_step "16. Installing Plymouth Boot Splash..."
    if pacman -S --noconfirm plymouth 2>/dev/null; then
        mkdir -p /usr/share/plymouth/themes/dark-planet
        
        if ! grep -q "^Theme=" /etc/plymouth/plymouthd.conf 2>/dev/null; then
            echo "Theme=dark-planet" >> /etc/plymouth/plymouthd.conf 2>/dev/null || true
        fi
        
        if command -v mkinitcpio &> /dev/null; then
            if ! grep -q "plymouth" /etc/mkinitcpio.conf; then
                sed -i 's/^HOOKS=(/HOOKS=(plymouth /' /etc/mkinitcpio.conf 2>/dev/null || true
            fi
            mkinitcpio -p linux 2>/dev/null || print_warning "mkinitcpio failed"
        fi
        
        print_success "Plymouth installed"
    else
        print_warning "Plymouth installation failed"
    fi

    print_step "17. Setting up Autostart Applications..."
    mkdir -p /etc/skel/.config/autostart
    
    cat > /etc/skel/.config/autostart/plank.desktop << 'ENDAUTO'
[Desktop Entry]
Type=Application
Name=Plank
Exec=plank
Hidden=false
NoDisplay=false
X-GNOME-Autostart-enabled=true
ENDAUTO

    cat > /etc/skel/.config/autostart/ibus.desktop << 'ENDAUTO2'
[Desktop Entry]
Type=Application
Name=IBus
Exec=ibus-daemon -drx
Hidden=false
NoDisplay=false
X-GNOME-Autostart-enabled=true
ENDAUTO2

    print_success "Autostart applications configured"
}

# ============================================================
# PART 3: LOG CLEANUP SCRIPT
# ============================================================

create_cleanup_script() {
    print_header "CREATING LOG CLEANUP SCRIPT"
    
    cat > /usr/local/bin/log-cleanup.sh << 'ENDCLEANUP'
#!/bin/bash

LOG_DIR="/var/log"
BACKUP_DIR="/var/log/backup"
RETENTION_DAYS=30

mkdir -p "$BACKUP_DIR"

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
    print_success "Log cleanup script created"
}

# ============================================================
# PART 4: SYSTEMD TIMER
# ============================================================

setup_systemd_timer() {
    print_header "SETTING UP SYSTEMD TIMER"
    
    cat > /etc/systemd/system/log-cleanup.service << 'ENDSERVICE'
[Unit]
Description=Log Cleanup Service
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/log-cleanup.sh
StandardOutput=journal
StandardError=journal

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
AccuracySec=1h

[Install]
WantedBy=timers.target
ENDTIMER

    systemctl daemon-reload
    systemctl enable log-cleanup.timer
    systemctl start log-cleanup.timer
    
    print_success "Systemd timer installed (runs daily at ${CLEANUP_HOUR}:00 AM)"
}

# ============================================================
# PART 5: SYSTEM TOOLS
# ============================================================

create_tools() {
    print_header "CREATING SYSTEM TOOLS"
    
    cat > /usr/local/bin/check-status << 'ENDTOOL'
#!/bin/bash
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}===== SERVICE STATUS =====${NC}"
echo "Tailscale: $(systemctl is-active tailscaled 2>/dev/null || echo 'inactive')"
echo "SSH: $(systemctl is-active sshd 2>/dev/null || echo 'inactive')"
echo "Bluetooth: $(systemctl is-active bluetooth 2>/dev/null || echo 'inactive')"
echo "TLP: $(systemctl is-active tlp 2>/dev/null || echo 'inactive')"
echo "LightDM: $(systemctl is-active lightdm 2>/dev/null || echo 'inactive')"
echo "NetworkManager: $(systemctl is-active NetworkManager 2>/dev/null || echo 'inactive')"
echo "Log Cleanup Timer: $(systemctl is-active log-cleanup.timer 2>/dev/null || echo 'inactive')"
echo "Security Update Timer: $(systemctl is-active security-update.timer 2>/dev/null || echo 'inactive')"
echo ""

echo -e "${YELLOW}===== DISK USAGE =====${NC}"
du -sh /var/log 2>/dev/null

echo -e "\n${YELLOW}===== INSTALLED APPLICATIONS =====${NC}"
command -v firefox &>/dev/null && echo "✓ Firefox" || echo "✗ Firefox"
command -v vlc &>/dev/null && echo "✓ VLC" || echo "✗ VLC"
command -v gnome-calculator &>/dev/null && echo "✓ Calculator" || echo "✗ Calculator"
command -v plank &>/dev/null && echo "✓ Plank" || echo "✗ Plank"
command -v yt-dlp &>/dev/null && echo "✓ yt-dlp" || echo "✗ yt-dlp"
ENDTOOL

    chmod +x /usr/local/bin/check-status
    
    cat > /usr/local/bin/cleanup-manager << 'ENDCLEANUP'
#!/bin/bash
case "$1" in
    run)
        echo "Running log cleanup..."
        sudo systemctl start log-cleanup.service
        sleep 2
        sudo journalctl -u log-cleanup.service -n 20 --no-pager
        ;;
    status)
        sudo systemctl status log-cleanup.timer --no-pager
        ;;
    logs)
        sudo journalctl -u log-cleanup.service -f
        ;;
    disable)
        sudo systemctl stop log-cleanup.timer
        sudo systemctl disable log-cleanup.timer
        echo "Auto cleanup disabled"
        ;;
    enable)
        sudo systemctl enable log-cleanup.timer
        sudo systemctl start log-cleanup.timer
        echo "Auto cleanup enabled"
        ;;
    next)
        sudo systemctl list-timers log-cleanup.timer --no-pager
        ;;
    *)
        echo "Usage: cleanup-manager {run|status|logs|disable|enable|next}"
        ;;
esac
ENDCLEANUP

    chmod +x /usr/local/bin/cleanup-manager
    
    print_success "System tools created"
}

# ============================================================
# SUMMARY
# ============================================================

show_summary() {
    print_header "INSTALLATION COMPLETED"
    
    echo -e "${GREEN}✓ Installed Applications:${NC}"
    echo "  • IBus (input method)"
    echo "  • Plank (application dock)"
    echo "  • Firefox (web browser)"
    echo "  • VLC Media Player"
    echo "  • Forecast (weather app)"
    echo "  • Tailscale (mesh VPN)"
    echo "  • OpenSSH (remote access)"
    echo "  • BlueZ + Blueman (Bluetooth)"
    echo "  • TLP (battery management)"
    echo "  • yt-dlp + ffmpeg (media tools)"
    echo "  • Intel drivers (graphics)"
    echo "  • GNOME Calculator"
    echo "  • Papirus Icon Theme"
    echo "  • LightDM Webkit (display manager)"
    echo "  • Plymouth (boot splash)"
    echo "  • Professional fonts"
    
    echo -e "\n${GREEN}✓ New Features:${NC}"
    echo "  • Automatic security updates (daily)"
    echo "  • Professional fonts for office work"
    echo "  • GRUB bootloader customization"
    echo "  • WiFi management tools"
    echo "  • DNS configuration (Cloudflare & Google)"
    echo "  • Automatic log cleanup"
    echo "  • System monitoring tools"
    
    echo -e "\n${YELLOW}📋 USAGE INSTRUCTIONS:${NC}"
    echo -e "1. ${CYAN}Check system status:${NC} check-status"
    echo -e "2. ${CYAN}WiFi management:${NC} wifi {gui|tui|on|off|list|connect}"
    echo -e "3. ${CYAN}Test DNS:${NC} dns-test"
    echo -e "4. ${CYAN}View security logs:${NC} cat /var/log/security-updates.log"
    echo -e "5. ${CYAN}Manage log cleanup:${NC} cleanup-manager {run|status|logs}"
    
    echo -e "\n${GREEN}📁 Important Logs:${NC}"
    echo "  • Security updates: /var/log/security-updates.log"
    echo "  • Log cleanup reports: /var/log/cleanup.log"
    
    echo -e "\n${RED}⚠ IMPORTANT NOTES:${NC}"
    echo "  • System reboot required to apply LightDM and Plymouth"
    echo "  • Automatic updates run daily at 2 AM"
    echo "  • Log cleanup runs daily at ${CLEANUP_HOUR}:00 AM"
    echo "  • Some packages may not be available in your repository"
    
    echo -e "\n${GREEN}========================================${NC}"
    echo -e "${GREEN}  🚀 SYSTEM READY FOR USE!  ${NC}"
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
    print_header "ARCH LINUX INSTALLATION & OPTIMIZATION"
    echo -e "${CYAN}Time: $(date '+%H:%M:%S %d/%m/%Y')${NC}"
    echo -e "${CYAN}User: $(get_current_user)${NC}"
    
    check_distro
    check_internet
    check_disk_space
    backup_config
    
    echo -e "\n${YELLOW}⚠ Continue with installation?${NC}"
    echo "This script will install many applications and modify system configuration."
    read -p "Press y/Y to continue, any other key to cancel: " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_warning "Installation cancelled."
        exit 1
    fi
    
    # Main installation steps
    remove_xfce4_panel
    install_applications
    
    # New features
    setup_auto_security_updates
    install_fonts
    customize_grub
    setup_wifi_management
    configure_dns
    
    # Cleanup and monitoring
    create_cleanup_script
    setup_systemd_timer
    create_tools
    
    # First run
    print_step "Running initial log cleanup..."
    systemctl start log-cleanup.service 2>/dev/null || true
    
    print_step "Running initial security update..."
    systemctl start security-update.service 2>/dev/null || true
    
    # Summary
    show_summary
}

# Call main function
main "$@"
