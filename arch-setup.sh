#!/bin/bash

# ============================================================
# ARCH LINUX INSTALLATION & OPTIMIZATION SCRIPT WITH GUI, NANO & GIT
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
SCRIPT_NAME="arch-setup-complete.sh"
GITHUB_REPO="https://raw.githubusercontent.com/YOUR_USERNAME/YOUR_REPO/main"
SCRIPT_DIR="/opt/arch-setup"
UPDATE_CHECK_HOUR=12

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
    if [ "$available" -lt 15 ]; then
        print_error "Disk space < 15GB ($available GB)! Not enough for installation with GUI."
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
# FEATURE 0: INSTALL GIT
# ============================================================

install_git() {
    print_header "INSTALLING GIT"
    
    print_step "Installing Git..."
    if pacman -S --noconfirm git; then
        print_success "Git installed successfully"
        
        # Create git configuration
        print_step "Configuring Git..."
        
        # Global git config
        git config --global core.editor nano 2>/dev/null || true
        git config --global core.pager "less -R" 2>/dev/null || true
        git config --global color.ui true 2>/dev/null || true
        
        # Create git helper scripts
        cat > /usr/local/bin/git-clone-and-setup << 'ENDGITCLONE'
#!/bin/bash
# Git clone helper script

if [ -z "$1" ]; then
    echo "Usage: git-clone-and-setup <github_url> [target_dir]"
    echo ""
    echo "Examples:"
    echo "  git-clone-and-setup https://github.com/user/repo"
    echo "  git-clone-and-setup https://github.com/user/repo /opt/myapp"
    exit 1
fi

REPO_URL="$1"
TARGET_DIR="${2:-./${REPO_URL##*/}}"
TARGET_DIR="${TARGET_DIR%.git}"

echo "Cloning repository..."
git clone "$REPO_URL" "$TARGET_DIR"

if [ -f "$TARGET_DIR/setup.sh" ]; then
    echo "Found setup.sh, making it executable..."
    chmod +x "$TARGET_DIR/setup.sh"
    echo "To run setup: cd $TARGET_DIR && ./setup.sh"
elif [ -f "$TARGET_DIR/install.sh" ]; then
    echo "Found install.sh, making it executable..."
    chmod +x "$TARGET_DIR/install.sh"
    echo "To run install: cd $TARGET_DIR && ./install.sh"
fi

echo "Repository cloned to: $TARGET_DIR"
ENDGITCLONE

        chmod +x /usr/local/bin/git-clone-and-setup
        
        # Create git status checker
        cat > /usr/local/bin/git-quick-status << 'ENDGITSTATUS'
#!/bin/bash
# Quick git repository status checker

if [ -z "$1" ]; then
    echo "Usage: git-quick-status <directory>"
    echo ""
    echo "Examples:"
    echo "  git-quick-status /opt/myrepo"
    echo "  git-quick-status ."
    exit 1
fi

REPO_DIR="$1"

if [ ! -d "$REPO_DIR/.git" ]; then
    echo "Error: Not a git repository: $REPO_DIR"
    exit 1
fi

cd "$REPO_DIR"

echo "===== GIT STATUS ====="
echo ""
echo "Repository: $(basename $(git rev-parse --show-toplevel))"
echo "Branch: $(git rev-parse --abbrev-ref HEAD)"
echo "Remote: $(git config --get remote.origin.url)"
echo ""
echo "Status:"
git status -s

echo ""
echo "Latest commits:"
git log --oneline -5

echo ""
echo "Total commits: $(git rev-list --all --count)"
ENDGITSTATUS

        chmod +x /usr/local/bin/git-quick-status
        
        print_success "Git configured and helpers created"
        echo -e "\n${GREEN}Git helpers:${NC}"
        echo "  • git-clone-and-setup <url> - Clone and setup"
        echo "  • git-quick-status <dir> - Check repo status"
    else
        print_error "Failed to install Git"
        return 1
    fi
}

# ============================================================
# FEATURE 1: INSTALL NANO TEXT EDITOR
# ============================================================

install_nano() {
    print_header "INSTALLING NANO TEXT EDITOR"
    
    print_step "Installing Nano..."
    if pacman -S --noconfirm nano; then
        print_success "Nano installed successfully"
        
        print_step "Configuring Nano..."
        cat > /etc/nanorc << 'ENDNANORC'
# Nano configuration file

set smooth
set autoindent
set linenumbers
set titlecolor brightwhite,blue
set statuscolor brightwhite,blue
set showcursor
include "/usr/share/nano/*.nanorc"
set backup
set backupdir "~/.nano_backups"
set nowrap
set color brightwhite,blue "^..*"
set color green "^(### |## |# )"
set color brightgreen "[[:space:]]+$"
set tabsize 4
set tabstospaces
ENDNANORC

        mkdir -p /root/.nano_backups
        cp /etc/nanorc /etc/skel/.nanorc
        mkdir -p /etc/skel/.nano_backups
        
        print_success "Nano configured"
    else
        print_error "Failed to install Nano"
        return 1
    fi
}

# ============================================================
# FEATURE 2: AUTO UPDATE FROM GITHUB
# ============================================================

setup_auto_update() {
    print_header "SETTING UP AUTO-UPDATE FROM GITHUB"
    
    # Create script directory
    mkdir -p "$SCRIPT_DIR"
    
    # Create update checker
    cat > /usr/local/bin/update-arch-setup << 'ENDUPDATESCRIPT'
#!/bin/bash
# Update Arch setup script from GitHub

SCRIPT_DIR="/opt/arch-setup"
GITHUB_REPO="${1:-https://raw.githubusercontent.com/YOUR_USERNAME/YOUR_REPO/main}"
SCRIPT_NAME="arch-setup-complete.sh"
LOCAL_SCRIPT="$SCRIPT_DIR/$SCRIPT_NAME"
REMOTE_SCRIPT="$GITHUB_REPO/$SCRIPT_NAME"
BACKUP_DIR="$SCRIPT_DIR/backups"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${YELLOW}===== CHECKING FOR UPDATES =====${NC}"
echo ""

# Create backup directory
mkdir -p "$BACKUP_DIR"

# Check if script exists locally
if [ ! -f "$LOCAL_SCRIPT" ]; then
    echo -e "${YELLOW}Local script not found, downloading...${NC}"
    wget -O "$LOCAL_SCRIPT" "$REMOTE_SCRIPT" 2>/dev/null || \
    curl -o "$LOCAL_SCRIPT" "$REMOTE_SCRIPT" 2>/dev/null || {
        echo -e "${RED}Failed to download script${NC}"
        exit 1
    }
    chmod +x "$LOCAL_SCRIPT"
    echo -e "${GREEN}✓ Script downloaded to $LOCAL_SCRIPT${NC}"
    exit 0
fi

# Download remote version
TEMP_FILE="/tmp/arch-setup-remote.sh"
wget -O "$TEMP_FILE" "$REMOTE_SCRIPT" 2>/dev/null || \
curl -o "$TEMP_FILE" "$REMOTE_SCRIPT" 2>/dev/null || {
    echo -e "${RED}Failed to check for updates${NC}"
    exit 1
}

# Compare versions
LOCAL_MD5=$(md5sum "$LOCAL_SCRIPT" | awk '{print $1}')
REMOTE_MD5=$(md5sum "$TEMP_FILE" | awk '{print $1}')

if [ "$LOCAL_MD5" = "$REMOTE_MD5" ]; then
    echo -e "${GREEN}✓ Script is up to date${NC}"
    echo "Local MD5:  $LOCAL_MD5"
    rm -f "$TEMP_FILE"
    exit 0
else
    echo -e "${YELLOW}Update available!${NC}"
    echo "Local MD5:   $LOCAL_MD5"
    echo "Remote MD5: $REMOTE_MD5"
    echo ""
    
    # Backup local version
    BACKUP_FILE="$BACKUP_DIR/$SCRIPT_NAME.backup_$(date +%Y%m%d_%H%M%S)"
    cp "$LOCAL_SCRIPT" "$BACKUP_FILE"
    echo -e "${GREEN}✓ Backup saved: $BACKUP_FILE${NC}"
    
    # Replace with new version
    cp "$TEMP_FILE" "$LOCAL_SCRIPT"
    chmod +x "$LOCAL_SCRIPT"
    echo -e "${GREEN}✓ Script updated${NC}"
    echo ""
    echo "To run updated script:"
    echo "  sudo $LOCAL_SCRIPT"
    
    rm -f "$TEMP_FILE"
    exit 0
fi
ENDUPDATESCRIPT

    chmod +x /usr/local/bin/update-arch-setup
    
    # Create systemd service and timer for auto-update
    cat > /etc/systemd/system/arch-setup-update.service << 'ENDUPDATESERVICE'
[Unit]
Description=Arch Setup Auto-Update Check
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/update-arch-setup
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
ENDUPDATESERVICE

    cat > /etc/systemd/system/arch-setup-update.timer << ENDUPDATETIMER
[Unit]
Description=Arch Setup Auto-Update Check Timer
Requires=arch-setup-update.service

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=3600

[Install]
WantedBy=timers.target
ENDUPDATETIMER

    systemctl daemon-reload
    systemctl enable arch-setup-update.timer
    systemctl start arch-setup-update.timer
    
    print_success "Auto-update configured"
    echo -e "\n${GREEN}Update commands:${NC}"
    echo "  • update-arch-setup - Check and update script"
    echo "  • update-arch-setup <github_url> - Update from custom URL"
}

# ============================================================
# FEATURE 3: SYSTEM UPDATE COMMAND
# ============================================================

setup_system_update() {
    print_header "SETTING UP SYSTEM UPDATE COMMANDS"
    
    # Create comprehensive update script
    cat > /usr/local/bin/system-update << 'ENDSYSTEMUPDATE'
#!/bin/bash
# Comprehensive system update script

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}===== ARCH LINUX SYSTEM UPDATE =====${NC}"
echo ""

# Update pacman package list
echo -e "${YELLOW}1. Updating pacman database...${NC}"
sudo pacman -Sy

# Full system upgrade
echo -e "\n${YELLOW}2. Performing full system upgrade...${NC}"
sudo pacman -Syu --noconfirm

# Update AUR packages (if yay installed)
if command -v yay &> /dev/null; then
    echo -e "\n${YELLOW}3. Updating AUR packages...${NC}"
    yay -Syu --noconfirm
else
    echo -e "\n${YELLOW}3. Yay not installed, skipping AUR updates${NC}"
fi

# Update Snap packages (if installed)
if command -v snap &> /dev/null; then
    echo -e "\n${YELLOW}4. Updating Snap packages...${NC}"
    sudo snap refresh
else
    echo -e "\n${YELLOW}4. Snap not installed, skipping Snap updates${NC}"
fi

# Clean cache
echo -e "\n${YELLOW}5. Cleaning package cache...${NC}"
sudo pacman -Sc --noconfirm

# Update font cache
echo -e "\n${YELLOW}6. Updating font cache...${NC}"
fc-cache -fv

# Check if reboot needed
if [ -f /var/run/reboot-required ]; then
    echo -e "\n${RED}⚠ System reboot required!${NC}"
    echo -e "Run: ${GREEN}sudo reboot${NC}"
fi

echo -e "\n${GREEN}✓ System update completed!${NC}"
ENDSYSTEMUPDATE

    chmod +x /usr/local/bin/system-update
    
    # Create quick update aliases
    cat > /usr/local/bin/update-system << 'ENDUPDATE'
#!/bin/bash
# Quick alias for system-update
exec system-update "$@"
ENDUPDATE

    chmod +x /usr/local/bin/update-system
    
    # Create pacman-only update
    cat > /usr/local/bin/pacman-update << 'ENDPACMANUPDATE'
#!/bin/bash
# Update only pacman packages

echo "Updating Arch Linux packages..."
sudo pacman -Syu --noconfirm
echo "Done!"
ENDPACMANUPDATE

    chmod +x /usr/local/bin/pacman-update
    
    print_success "System update commands created"
    echo -e "\n${GREEN}Update commands:${NC}"
    echo "  • system-update or update-system - Full system update"
    echo "  • pacman-update - Update pacman packages only"
}

# ============================================================
# FEATURE 4: AUTO SECURITY UPDATES
# ============================================================

setup_auto_security_updates() {
    print_header "AUTOMATIC SECURITY UPDATES"
    
    cat > /usr/local/bin/security-update << 'ENDSCRIPT'
#!/bin/bash
LOG_FILE="/var/log/security-updates.log"
DATE=$(date '+%Y-%m-%d %H:%M:%S')

log_message() {
    echo "[$DATE] $1" | tee -a "$LOG_FILE"
}

log_message "========== SECURITY UPDATE STARTED =========="
pacman -Sy --noconfirm 2>&1 | tee -a "$LOG_FILE"
pacman -Syu --noconfirm 2>&1 | tee -a "$LOG_FILE"

if command -v yay &> /dev/null; then
    yay -Syu --noconfirm 2>&1 | tee -a "$LOG_FILE"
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

    print_success "Automatic security updates configured"
}

# ============================================================
# FEATURE 5: INSTALL PROFESSIONAL FONTS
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
# FEATURE 6: CUSTOMIZE GRUB BOOTLOADER
# ============================================================

customize_grub() {
    print_header "GRUB BOOTLOADER CUSTOMIZATION"
    
    if ! command -v grub-mkconfig &> /dev/null; then
        print_warning "GRUB not installed! Installing..."
        pacman -S --noconfirm grub efibootmgr 2>/dev/null || pacman -S --noconfirm grub
    fi
    
    print_step "Configuring GRUB..."
    
    cp /etc/default/grub /etc/default/grub.bak 2>/dev/null || true
    
    cat > /etc/default/grub << 'ENDGRUB'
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
    
    grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || print_warning "Cannot update GRUB"
    
    print_success "GRUB bootloader customized"
}

# ============================================================
# FEATURE 7: WIFI MANAGEMENT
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
fi
ENDWIFI

    chmod +x /usr/local/bin/wifi
    print_success "WiFi Manager configured"
}

# ============================================================
# FEATURE 8: DNS CONFIGURATION
# ============================================================

configure_dns() {
    print_header "DNS CONFIGURATION"
    
    print_step "Configuring DNS..."
    
    cp /etc/resolv.conf /etc/resolv.conf.bak 2>/dev/null || true
    
    cat > /etc/resolv.conf << 'ENDDNS'
nameserver 1.1.1.1
nameserver 1.0.0.1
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
# PART 2: INSTALL XFCE4 DESKTOP ENVIRONMENT
# ============================================================

install_desktop_environment() {
    print_header "INSTALLING XFCE4 DESKTOP ENVIRONMENT"
    
    print_step "1. Installing X Server..."
    if pacman -S --noconfirm xorg-server xorg-xinit xorg-xrandr mesa 2>/dev/null; then
        print_success "X Server installed"
    else
        print_warning "X Server installation may have issues"
    fi

    print_step "2. Installing Xfce4 Desktop Environment..."
    if pacman -S --noconfirm xfce4 xfce4-goodies 2>/dev/null; then
        print_success "Xfce4 installed"
    else
        print_warning "Xfce4 installation may have issues"
    fi

    print_step "3. Installing LightDM Display Manager..."
    if pacman -S --noconfirm lightdm lightdm-gtk-greeter 2>/dev/null; then
        mkdir -p /etc/lightdm/lightdm-gtk-greeter.conf.d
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
        print_success "LightDM installed and configured"
    else
        print_warning "LightDM installation may have issues"
    fi

    print_step "4. Installing Plymouth Boot Splash..."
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

    print_step "5. Creating .xinitrc for manual X startup..."
    cat > /etc/skel/.xinitrc << 'ENDXINITRC'
#!/bin/bash
exec startxfce4
ENDXINITRC
    
    chmod +x /etc/skel/.xinitrc
    print_success ".xinitrc created"
}

# ============================================================
# PART 3: INSTALL APPLICATIONS
# ============================================================

install_applications() {
    print_header "INSTALLING APPLICATIONS"
    
    print_step "Updating system..."
    pacman -Syu --noconfirm
    print_success "System updated"

    print_step "1. Installing Input Method (IBus)..."
    if pacman -S --noconfirm ibus; then
        cat > /etc/environment << 'ENDIBUS'
GTK_IM_MODULE=ibus
QT_IM_MODULE=ibus
XMODIFIERS=@im=ibus
ENDIBUS
        print_success "IBus installed"
    else
        print_warning "IBus installation may have issues"
    fi

    print_step "2. Installing Firefox..."
    if pacman -S --noconfirm firefox; then
        print_success "Firefox installed"
    else
        print_warning "Firefox installation failed"
    fi

    print_step "3. Installing VLC..."
    if pacman -S --noconfirm vlc 2>/dev/null; then
        print_success "VLC installed"
    else
        print_warning "VLC installation failed"
    fi

    print_step "4. Installing Tailscale..."
    if pacman -S --noconfirm tailscale; then
        systemctl enable tailscaled 2>/dev/null || true
        systemctl start tailscaled 2>/dev/null || true
        print_success "Tailscale installed"
    else
        print_warning "Tailscale installation failed"
    fi

    print_step "5. Installing OpenSSH..."
    if pacman -S --noconfirm openssh; then
        systemctl enable sshd 2>/dev/null || true
        systemctl start sshd 2>/dev/null || true
        print_success "OpenSSH installed"
    else
        print_warning "OpenSSH installation failed"
    fi

    print_step "6. Installing Bluetooth..."
    if pacman -S --noconfirm bluez bluez-utils blueman; then
        systemctl enable bluetooth 2>/dev/null || true
        systemctl start bluetooth 2>/dev/null || true
        print_success "Bluetooth installed"
    else
        print_warning "Bluetooth installation failed"
    fi

    print_step "7. Installing TLP (Battery Manager)..."
    if pacman -S --noconfirm tlp tlp-rdw; then
        cat > /etc/tlp.conf << ENDTLP
START_CHARGE_THRESH_BAT0=$START_CHARGE
STOP_CHARGE_THRESH_BAT0=$STOP_CHARGE
ENDTLP
        systemctl enable tlp 2>/dev/null || true
        systemctl start tlp 2>/dev/null || true
        print_success "TLP installed"
    else
        print_warning "TLP installation failed"
    fi

    print_step "8. Installing yt-dlp..."
    if pacman -S --noconfirm yt-dlp ffmpeg 2>/dev/null; then
        print_success "yt-dlp installed"
    else
        pacman -S --noconfirm yt-dlp 2>/dev/null && print_success "yt-dlp installed" || print_warning "yt-dlp installation failed"
    fi

    print_step "9. Installing GNOME Calculator..."
    if pacman -S --noconfirm gnome-calculator 2>/dev/null; then
        print_success "GNOME Calculator installed"
    else
        print_warning "GNOME Calculator installation failed"
    fi

    print_step "10. Installing Papirus Icon Theme..."
    if pacman -S --noconfirm papirus-icon-theme 2>/dev/null; then
        print_success "Papirus Icon Theme installed"
    else
        print_warning "Papirus Icon Theme installation failed"
    fi

    print_step "11. Installing Additional Packages..."
    pacman -S --noconfirm networkmanager wpa_supplicant wireless_tools logrotate \
        gstreamer gst-plugins-base gst-plugins-good 2>/dev/null || print_warning "Some packages may not be available"
    print_success "Additional packages installed"

    print_step "12. Setting up Autostart Applications..."
    mkdir -p /etc/skel/.config/autostart
    
    cat > /etc/skel/.config/autostart/ibus.desktop << 'ENDAUTO'
[Desktop Entry]
Type=Application
Name=IBus
Exec=ibus-daemon -drx
Hidden=false
NoDisplay=false
X-GNOME-Autostart-enabled=true
ENDAUTO

    print_success "Autostart applications configured"
}

# ============================================================
# PART 4: LOG CLEANUP SCRIPT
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
# PART 5: SYSTEMD TIMER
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
    
    print_success "Systemd timer installed"
}

# ============================================================
# PART 6: SYSTEM TOOLS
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
echo "LightDM: $(systemctl is-active lightdm 2>/dev/null || echo 'inactive')"
echo "Xfce4: $(pgrep xfce4-panel > /dev/null && echo 'running' || echo 'stopped')"
echo "Tailscale: $(systemctl is-active tailscaled 2>/dev/null || echo 'inactive')"
echo "SSH: $(systemctl is-active sshd 2>/dev/null || echo 'inactive')"
echo "Bluetooth: $(systemctl is-active bluetooth 2>/dev/null || echo 'inactive')"
echo "TLP: $(systemctl is-active tlp 2>/dev/null || echo 'inactive')"
echo "NetworkManager: $(systemctl is-active NetworkManager 2>/dev/null || echo 'inactive')"
echo ""

echo -e "${YELLOW}===== DISK USAGE =====${NC}"
du -sh /var/log 2>/dev/null

echo -e "\n${YELLOW}===== INSTALLED APPLICATIONS =====${NC}"
command -v firefox &>/dev/null && echo "✓ Firefox" || echo "✗ Firefox"
command -v vlc &>/dev/null && echo "✓ VLC" || echo "✗ VLC"
command -v gnome-calculator &>/dev/null && echo "✓ Calculator" || echo "✗ Calculator"
command -v startxfce4 &>/dev/null && echo "✓ Xfce4" || echo "✗ Xfce4"
command -v nano &>/dev/null && echo "✓ Nano" || echo "✗ Nano"
command -v git &>/dev/null && echo "✓ Git" || echo "✗ Git"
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
    
    echo -e "${GREEN}✓ Version Control:${NC}"
    echo "  • Git (version control system)"
    echo "  • git-clone-and-setup - Clone & setup repos"
    echo "  • git-quick-status - Check repo status"
    
    echo -e "\n${GREEN}✓ Text Editor:${NC}"
    echo "  • Nano (text editor with syntax highlighting)"
    
    echo -e "\n${GREEN}✓ Update Management:${NC}"
    echo "  • system-update / update-system - Full system update"
    echo "  • pacman-update - Update pacman packages"
    echo "  • update-arch-setup - Update setup script from GitHub"
    echo "  • Auto-update timer (checks daily)"
    
    echo -e "\n${GREEN}✓ Desktop Environment:${NC}"
    echo "  • Xfce4 (desktop environment)"
    echo "  • LightDM (display manager)"
    echo "  • X Server (display server)"
    echo "  • Plymouth (boot splash)"
    echo "  • Papirus Icon Theme"
    
    echo -e "\n${GREEN}✓ Installed Applications:${NC}"
    echo "  • Firefox, VLC, GNOME Calculator"
    echo "  • IBus, Tailscale, OpenSSH, Bluetooth"
    echo "  • TLP, yt-dlp, ffmpeg"
    
    echo -e "\n${YELLOW}📋 QUICK COMMANDS:${NC}"
    echo -e "  ${CYAN}Update System:${NC}"
    echo "    system-update              # Full update"
    echo "    pacman-update              # Pacman only"
    echo ""
    echo -e "  ${CYAN}Git Management:${NC}"
    echo "    git-clone-and-setup <url>  # Clone & setup"
    echo "    git-quick-status <dir>     # Check status"
    echo ""
    echo -e "  ${CYAN}Script Management:${NC}"
    echo "    update-arch-setup          # Update from GitHub"
    echo "    update-arch-setup <url>    # Update from custom URL"
    echo ""
    echo -e "  ${CYAN}Text Editing:${NC}"
    echo "    nano filename              # Edit file"
    echo ""
    echo -e "  ${CYAN}System Info:${NC}"
    echo "    check-status               # Check services"
    echo "    cleanup-manager status     # View cleanup schedule"
    
    echo -e "\n${YELLOW}📂 SCRIPT LOCATION:${NC}"
    echo "  Scripts stored at: $SCRIPT_DIR"
    echo "  Backups: $SCRIPT_DIR/backups"
    
    echo -e "\n${YELLOW}🔄 HOW TO UPDATE SCRIPT FROM GITHUB:${NC}"
    echo "  1. Upload script to GitHub"
    echo "  2. Edit GITHUB_REPO in script: https://raw.githubusercontent.com/YOUR_USERNAME/YOUR_REPO/main"
    echo "  3. Run: update-arch-setup"
    echo "  4. Auto-update checks daily at $UPDATE_CHECK_HOUR:00"
    
    echo -e "\n${YELLOW}📋 HOW TO START GUI:${NC}"
    echo "  sudo systemctl start lightdm"
    echo "  or"
    echo "  startxfce4"
    
    echo -e "\n${GREEN}========================================${NC}"
    echo -e "${GREEN}  🚀 SYSTEM FULLY CONFIGURED!  ${NC}"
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
    print_header "ARCH LINUX COMPLETE SETUP WITH GIT & AUTO-UPDATE"
    echo -e "${CYAN}Time: $(date '+%H:%M:%S %d/%m/%Y')${NC}"
    echo -e "${CYAN}User: $(get_current_user)${NC}"
    
    check_distro
    check_internet
    check_disk_space
    backup_config
    
    echo -e "\n${YELLOW}⚠ Continue with installation?${NC}"
    echo "This will install GUI, Git, Nano, and auto-update features."
    read -p "Press y/Y to continue, any other key to cancel: " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_warning "Installation cancelled."
        exit 1
    fi
    
    # Main installation steps
    install_git
    install_nano
    setup_auto_update
    setup_system_update
    remove_xfce4_panel
    install_desktop_environment
    install_applications
    
    # Features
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
    print_step "Running initial security update..."
    systemctl start security-update.service 2>/dev/null || true
    
    # Summary
    show_summary
}

# Call main function
main "$@"
