#!/usr/bin/env zsh
# =============================================================================
#  install.zsh — Script de configuração para Arch Linux + Hyprland
#  Uso: zsh install.zsh [--dry-run]
# =============================================================================

set -euo pipefail

# -----------------------------------------------------------------------------
# Configuração global
# -----------------------------------------------------------------------------
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
BACKUP_DIR="$HOME/.dotfiles_backup/$(date +%Y%m%d_%H%M%S)"
DRY_RUN=false

[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

# -----------------------------------------------------------------------------
# Cores e logging
# -----------------------------------------------------------------------------
info()    { print -P "%F{blue}[INFO]%f  $*" }
success() { print -P "%F{green}[OK]%f    $*" }
warn()    { print -P "%F{yellow}[WARN]%f  $*" }
error()   { print -P "%F{red}[ERRO]%f  $*" >&2 }
section() { print -P "\n%F{magenta}%B==> $*%b%f" }

dry() {
  if $DRY_RUN; then
    print -P "%F{cyan}[DRY-RUN]%f $*"
  else
    eval "$*"
  fi
}

# -----------------------------------------------------------------------------
# Utilitários
# -----------------------------------------------------------------------------
confirm() {
  local prompt="${1:-Continuar?}"
  read "REPLY?$prompt [s/N] "
  [[ $REPLY =~ ^[Ss]$ ]]
}

backup_file() {
  local file="$1"
  if [[ -e "$file" ]]; then
    mkdir -p "$BACKUP_DIR"
    local dest="$BACKUP_DIR/${file##*/}"
    warn "Backup: $file → $dest"
    dry "cp -r '$file' '$dest'"
  fi
}

make_symlink() {
  local src="$1"
  local dest="$2"
  mkdir -p "$(dirname "$dest")"
  backup_file "$dest"
  dry "ln -s '$src' '${dest}.tmp'"
  dry "mv -T '${dest}.tmp' '$dest'"
  success "Symlink: $dest → $src"
}

pkg_installed() {
  pacman -Qi "$1" &>/dev/null
}

aur_helper() {
  if command -v paru &>/dev/null; then
    echo "paru"
  elif command -v yay &>/dev/null; then
    echo "yay"
  else
    echo ""
  fi
}

# -----------------------------------------------------------------------------
# Verificações iniciais
# -----------------------------------------------------------------------------
check_requirements() {
  section "Verificando ambiente"

  if [[ $EUID -eq 0 ]]; then
    error "Não rode este script como root!"
    exit 1
  fi
  success "Usuário não-root: OK"

  if ! command -v pacman &>/dev/null; then
    error "pacman não encontrado. Este script é para Arch Linux."
    exit 1
  fi
  success "pacman: OK"

  if $DRY_RUN; then
    warn "Modo DRY-RUN ativado — nenhuma alteração será feita."
  fi
}

# -----------------------------------------------------------------------------
# AUR helper
# -----------------------------------------------------------------------------
install_aur_helper() {
  section "AUR Helper"

  if [[ -n "$(aur_helper)" ]]; then
    success "$(aur_helper) já instalado, pulando."
    return
  fi

  warn "Nenhum AUR helper encontrado."
  confirm "Instalar o paru?" || { info "Pulando AUR helper."; return }

  dry "sudo pacman -S --needed --noconfirm base-devel git"
  dry "git clone https://aur.archlinux.org/paru.git /tmp/paru-build"
  dry "cd /tmp/paru-build && makepkg -si --noconfirm"
  dry "rm -rf /tmp/paru-build"
  success "paru instalado."
}

# -----------------------------------------------------------------------------
# Pacotes — edite as listas abaixo conforme sua necessidade
# -----------------------------------------------------------------------------
PACKAGES_PACMAN=(
  # --- Hyprland e Wayland ---
  hyprland
  xdg-desktop-portal-hyprland
  polkit-kde-agent
  qt5-wayland
  qt6-wayland
  waybar
  rofi
  wl-clipboard
  pavucontrol

  # --- Terminal e Shell ---
  kitty          # troque pelo seu terminal preferido
  zsh
  zsh-completions
  zsh-autosuggestions
  zsh-syntax-highlighting

  # --- Utilitários básicos ---
  git
  curl
  wget
  unzip
  ripgrep
  fd
  bat
  eza                # ls moderno
  fzf

  # --- Áudio ---
  pipewire
  pipewire-pulse
  wireplumber

  # --- Rede ---
  networkmanager
  nm-connection-editor

  # --- Fontes ---
  ttf-jetbrains-mono-nerd
  noto-fonts
  noto-fonts-emoji
)

PACKAGES_AUR=(
  wlogout
)

install_packages() {
  section "Instalando pacotes (pacman)"
  confirm "Instalar pacotes do pacman?" || { info "Pulando pacotes."; return }

  local to_install=()
  for pkg in "${PACKAGES_PACMAN[@]}"; do
    if pkg_installed "$pkg"; then
      info "$pkg já instalado, pulando."
    else
      to_install+=("$pkg")
    fi
  done

  if [[ ${#to_install[@]} -gt 0 ]]; then
    dry "sudo pacman -S --needed --noconfirm ${to_install[*]}"
    success "Pacotes pacman instalados."
  else
    success "Todos os pacotes já estavam instalados."
  fi
}

install_aur_packages() {
  section "Instalando pacotes (AUR)"

  local helper
  helper="$(aur_helper)"
  if [[ -z "$helper" ]]; then
    warn "Nenhum AUR helper disponível. Pulando pacotes AUR."
    return
  fi

  if [[ ${#PACKAGES_AUR[@]} -eq 0 ]]; then
    info "Nenhum pacote AUR configurado."
    return
  fi

  confirm "Instalar pacotes do AUR com $helper?" || { info "Pulando AUR."; return }

  local to_install=()
  for pkg in "${PACKAGES_AUR[@]}"; do
    if pkg_installed "$pkg"; then
      info "$pkg já instalado, pulando."
    else
      to_install+=("$pkg")
    fi
  done

  if [[ ${#to_install[@]} -gt 0 ]]; then
    dry "$helper -S --needed --noconfirm ${to_install[*]}"
    success "Pacotes AUR instalados."
  fi
}

# -----------------------------------------------------------------------------
# Symlinks dos dotfiles
# Formato: make_symlink <origem no dotfiles> <destino no sistema>
# -----------------------------------------------------------------------------
setup_symlinks() {
  section "Configurando symlinks dos dotfiles"

  if [[ ! -d "$DOTFILES_DIR" ]]; then
    warn "Diretório $DOTFILES_DIR não encontrado."
    confirm "Clonar seu repositório de dotfiles agora?" || { info "Pulando symlinks."; return }

    # Troque pela URL do seu repositório
    read "REPO?URL do repositório de dotfiles: "
    dry "git clone '$REPO' '$DOTFILES_DIR'"
  fi

  confirm "Criar symlinks?" || { info "Pulando symlinks."; return }

  # --- Hyprland ---
  make_symlink "$DOTFILES_DIR/hypr"       "$HOME/.config/hypr"

  # --- Zsh ---
  make_symlink "$DOTFILES_DIR/zsh/.zshrc" "$HOME/.zshrc"

  # --- Kitty (ou seu terminal) ---
  make_symlink "$DOTFILES_DIR/kitty"      "$HOME/.config/kitty"

  # --- Waybar (descomente se usar) ---
  make_symlink "$DOTFILES_DIR/waybar"   "$HOME/.config/waybar"

  # --- Rofi (descomente se usar) ---
  # make_symlink "$DOTFILES_DIR/rofi"     "$HOME/.config/rofi"

  # Adicione mais symlinks aqui seguindo o mesmo padrão

  success "Symlinks criados. Backup salvo em: $BACKUP_DIR"
}

# -----------------------------------------------------------------------------
# Configurações de sistema
# -----------------------------------------------------------------------------
configure_system() {
  section "Configurações de sistema"

  # Shell padrão
  if [[ "$SHELL" != "$(command -v zsh)" ]]; then
    confirm "Definir zsh como shell padrão?" && {
      dry "chsh -s $(command -v zsh) $USER"
      success "Shell padrão alterado para zsh. Faça logout para aplicar."
    }
  else
    success "zsh já é o shell padrão."
  fi

  # Habilitar serviços
  confirm "Habilitar NetworkManager?" && {
    dry "sudo systemctl enable --now NetworkManager"
    success "NetworkManager habilitado."
  }

  # Adicione outros serviços conforme necessário:
  # dry "sudo systemctl enable --now bluetooth"
  # dry "sudo systemctl enable --now pipewire"
}

# -----------------------------------------------------------------------------
# Configuração específica por máquina
# -----------------------------------------------------------------------------
configure_machine() {
  section "Configuração específica desta máquina"

  local machine_conf="$HOME/.config/machine.env"

  if [[ -f "$machine_conf" ]]; then
    info "Carregando $machine_conf"
    source "$machine_conf"
    return
  fi

  confirm "Criar arquivo de configuração da máquina ($machine_conf)?" || return

  # Detecta monitors disponíveis (requer hyprland ou wlr-randr instalado)
  info "Monitores detectados:"
  command -v wlr-randr &>/dev/null && wlr-randr || info "(wlr-randr não disponível)"

  read "MONITOR?Nome do monitor principal (ex: eDP-1): "
  read "RESOLUTION?Resolução (ex: 1920x1080): "
  read "REFRESH?Taxa de atualização (ex: 60): "
  read "SCALE?Escala (ex: 1 ou 1.5 para HiDPI): "

  dry "mkdir -p $(dirname $machine_conf)"
  if ! $DRY_RUN; then
    cat > "$machine_conf" <<EOF
# Configuração específica desta máquina
# Gerado por install.zsh em $(date)
MONITOR_NAME="$MONITOR"
MONITOR_RESOLUTION="$RESOLUTION"
MONITOR_REFRESH="$REFRESH"
MONITOR_SCALE="$SCALE"
EOF
  fi
  success "Arquivo criado em $machine_conf"
}

# -----------------------------------------------------------------------------
# Resumo final
# -----------------------------------------------------------------------------
summary() {
  section "Instalação concluída"
  success "Script finalizado!"

  print ""
  info "Próximos passos:"
  print "  1. Faça logout e login novamente (para aplicar o shell zsh)"
  print "  2. Inicie o Hyprland com: Hyprland"
  print "  3. Revise o arquivo ~/.config/machine.env"
  if [[ -d "$BACKUP_DIR" ]]; then
    print "  4. Backups dos arquivos anteriores estão em: $BACKUP_DIR"
  fi
  print ""
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
main() {
  print -P "\n%F{magenta}%B Arch Linux Setup Script %b%f"
  print    " ================================"
  $DRY_RUN && warn "Modo DRY-RUN — nenhuma alteração será aplicada.\n"

  check_requirements
  install_aur_helper
  install_packages
  install_aur_packages
  setup_symlinks
  configure_system
  configure_machine
  summary
}

main "$@"
