#!/usr/bin/env bash
#
# instal.sh — instala os scripts deste repositório no Nautilus e/ou no Luciole
# e, opcionalmente, configura todas as dependências necessárias.
#
# Uso: ./instal.sh [opções]
#
#   -m, --manager nautilus|luciole|ambos   gerenciador(es) de destino
#   -d, --deps completo|base|nenhum        nível de configuração de dependências
#   -y, --yes                              não pedir confirmação
#   -f, --force                            reinstalar extras de usuário
#       --dest DIR                         diretório de destino alternativo
#       --sem-backup                       não salvar backup do destino
#   -h, --help                             mostra esta ajuda
#
# Sem opções, o instalador pergunta interativamente.

set -uo pipefail

VERSAO="2.0.0"
DIR_REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CATEGORIAS=(Audio Criptografia Imagens PDF Segurança Videos)

XDG_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN_USUARIO="$HOME/.local/bin"

# Versões fixas dos extras baixados do GitHub
VER_UPSCALE="0.1.0"
VER_REALESRGAN="v0.2.5.0"
ARQ_REALESRGAN="realesrgan-ncnn-vulkan-20220424-ubuntu.zip"
VER_VTCLI="1.3.1"

DIR_UPSCALE="$XDG_DATA/upscale"
TMP_INST=""

# ---------------------------------------------------------------- saída ----

if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
    C_R=$'\033[0m'; C_I=$'\033[1;34m'; C_OK=$'\033[1;32m'
    C_W=$'\033[1;33m'; C_E=$'\033[1;31m'; C_B=$'\033[1m'
else
    C_R=""; C_I=""; C_OK=""; C_W=""; C_E=""; C_B=""
fi

info() { printf '%s[info]%s %s\n' "$C_I" "$C_R" "$*"; }
ok()   { printf '%s[ ok ]%s %s\n' "$C_OK" "$C_R" "$*"; }
aviso(){ printf '%s[aviso]%s %s\n' "$C_W" "$C_R" "$*" >&2; }
erro() { printf '%s[erro]%s %s\n' "$C_E" "$C_R" "$*" >&2; }
die()  { erro "$*"; exit 1; }
titulo(){ printf '\n%s== %s ==%s\n' "$C_B" "$*" "$C_R"; }

confirmar() {
    ((ASSUME_YES)) && return 0
    local resposta
    read -rp "$1 [S/n]: " resposta || return 1
    [[ -z $resposta || $resposta =~ ^[SsYy] ]]
}

menu() {
    local titulo_menu=$1; shift
    local -a opcoes=("$@")
    local i escolha
    printf '\n%s%s%s\n' "$C_B" "$titulo_menu" "$C_R" >&2
    for i in "${!opcoes[@]}"; do
        printf '  %s%d)%s %s\n' "$C_B" "$((i + 1))" "$C_R" "${opcoes[$i]}" >&2
    done
    while :; do
        read -rp "Opção [1]: " escolha || die "Entrada encerrada."
        escolha=${escolha:-1}
        if [[ $escolha =~ ^[0-9]+$ ]] && ((escolha >= 1 && escolha <= ${#opcoes[@]})); then
            printf '%s' "$escolha"
            return 0
        fi
        printf 'Opção inválida: %s\n' "$escolha" >&2
    done
}

ajuda() {
    sed -n '/^# Uso:/,/^# Sem opções/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
    printf '\nVersão %s\n' "$VERSAO"
}

limpar() { [[ -n $TMP_INST ]] && rm -rf -- "$TMP_INST"; }
trap limpar EXIT

# -------------------------------------------------------------- opções ----

MANAGER=""
DEPS_MODO=""
ASSUME_YES=0
FORCE=0
DEST_MANUAL=""
FAZER_BACKUP=1

while (($#)); do
    case $1 in
        -m|--manager)
            MANAGER=${2:-}; shift 2 ;;
        --manager=*)
            MANAGER=${1#*=}; shift ;;
        -d|--deps)
            DEPS_MODO=${2:-}; shift 2 ;;
        --deps=*)
            DEPS_MODO=${1#*=}; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        -f|--force) FORCE=1; shift ;;
        --dest)
            DEST_MANUAL=${2:-}; shift 2 ;;
        --dest=*)
            DEST_MANUAL=${1#*=}; shift ;;
        --sem-backup) FAZER_BACKUP=0; shift ;;
        -h|--help) ajuda; exit 0 ;;
        *) die "Opção desconhecida: $1 (use --help)" ;;
    esac
done

case "${MANAGER,,}" in
    nautilus|nautilo) MANAGER="nautilus" ;;
    luciole)          MANAGER="luciole" ;;
    ambos|both|all)   MANAGER="ambos" ;;
    "")               ;;
    *) die "Gerenciador inválido: $MANAGER (use nautilus, luciole ou ambos)" ;;
esac

case "${DEPS_MODO,,}" in
    completo|full|tudo) DEPS_MODO="completo" ;;
    base|sistema)       DEPS_MODO="base" ;;
    nenhum|none|nao|não) DEPS_MODO="nenhum" ;;
    "")                 ;;
    *) die "Valor inválido para --deps: $DEPS_MODO (use completo, base ou nenhum)" ;;
esac

if [[ -n $DEST_MANUAL && $MANAGER == "ambos" ]]; then
    die "--dest não pode ser usado com --manager ambos (os dois gerenciadores usariam a mesma pasta)."
fi

# ------------------------------------------------------------- ambiente ----

SO="$(uname -s)"
ARQ="$(uname -m)"

detectar_pm() {
    if command -v pacman >/dev/null 2>&1; then echo pacman
    elif command -v apt-get >/dev/null 2>&1; then echo apt
    elif command -v dnf >/dev/null 2>&1; then echo dnf
    elif command -v zypper >/dev/null 2>&1; then echo zypper
    else echo desconhecido
    fi
}
PM="$(detectar_pm)"
if ((EUID == 0)) || ! command -v sudo >/dev/null 2>&1; then SUDO=""; else SUDO="sudo"; fi

case $PM in
    pacman) PACOTES_BASE=(zenity imagemagick poppler ffmpeg gnupg python-pillow curl unzip) ;;
    apt)    PACOTES_BASE=(zenity imagemagick poppler-utils ffmpeg gnupg python3-pil python3-venv curl unzip) ;;
    dnf)    PACOTES_BASE=(zenity ImageMagick poppler-utils ffmpeg-free gnupg2 python3-pillow curl unzip) ;;
    zypper) PACOTES_BASE=(zenity ImageMagick poppler-tools ffmpeg gpg2 python3-Pillow curl unzip) ;;
    *)      PACOTES_BASE=() ;;
esac

pacote_instalado() {
    case $PM in
        pacman) pacman -Q "$1" >/dev/null 2>&1 ;;
        apt)    dpkg -s "$1" >/dev/null 2>&1 ;;
        dnf|zypper) rpm -q "$1" >/dev/null 2>&1 ;;
        *)      command -v "$1" >/dev/null 2>&1 ;;
    esac
}

destino_de() {
    if [[ -n $DEST_MANUAL ]]; then
        printf '%s' "$DEST_MANUAL"
        return
    fi
    case $1 in
        nautilus) printf '%s/nautilus/scripts' "$XDG_DATA" ;;
        luciole)  printf '%s/luciole/scripts' "$XDG_DATA" ;;
    esac
}

# ---------------------------------------------------------- dependências ----

instalar_pacotes_base() {
    titulo "Dependências do sistema"
    if ((${#PACOTES_BASE[@]} == 0)); then
        aviso "Gerenciador de pacotes não reconhecido; instale manualmente: zenity, imagemagick, poppler, ffmpeg, gnupg, pillow, curl, unzip."
        return 1
    fi

    local p faltando=()
    for p in "${PACOTES_BASE[@]}"; do
        pacote_instalado "$p" || faltando+=("$p")
    done

    if ((${#faltando[@]} == 0)); then
        ok "Todos os pacotes base já estão instalados."
        return 0
    fi

    info "Pacotes ausentes: ${faltando[*]}"
    if ! confirmar "Instalar agora com $PM (usa sudo)?"; then
        aviso "Instalação de pacotes ignorada."
        return 1
    fi

    case $PM in
        pacman) $SUDO pacman -S --needed --noconfirm "${faltando[@]}" ;;
        apt)    $SUDO apt-get update && $SUDO apt-get install -y "${faltando[@]}" ;;
        dnf)    $SUDO dnf install -y "${faltando[@]}" ;;
        zypper) $SUDO zypper --non-interactive install "${faltando[@]}" ;;
    esac || { erro "Falha ao instalar pacotes."; return 1; }
    ok "Pacotes base instalados."
}

verificar_vulkan() {
    if ! compgen -G "/usr/share/vulkan/icd.d/*.json" >/dev/null; then
        aviso "Nenhum driver Vulkan encontrado — o Real-ESRGAN (script Upscaler) não vai funcionar."
        aviso "Instale o driver da sua GPU, por exemplo: mesa (Arch: vulkan-radeon / vulkan-intel / nvidia-utils; Debian/Ubuntu: mesa-vulkan-drivers)."
    fi
}

escolher_venv_rembg() {
    local candidato
    for candidato in "$XDG_DATA/luciole/venvs/rembg" "$XDG_DATA/scripts-nautilus/rembg-venv"; do
        if [[ -x $candidato/bin/python ]] && "$candidato/bin/python" -c 'import rembg' 2>/dev/null; then
            printf '%s' "$candidato"
            return
        fi
    done
    printf '%s' "$XDG_DATA/scripts-nautilus/rembg-venv"
}

configurar_rembg() {
    titulo "rembg (script de assinaturas)"
    local venv
    venv="$(escolher_venv_rembg)"

    if [[ -x $venv/bin/python ]] && "$venv/bin/python" -c 'import rembg' 2>/dev/null && ((FORCE == 0)); then
        ok "rembg já disponível em $venv"
        VENV_PY="$venv/bin/python"
        return 0
    fi

    if ! python3 -c 'import venv' 2>/dev/null; then
        aviso "O módulo venv do Python não está disponível; pulei o rembg."
        return 1
    fi

    info "Criando ambiente Python em $venv (download de ~250 MB)"
    python3 -m venv "$venv" || { erro "Falha ao criar o venv."; return 1; }
    "$venv/bin/python" -m pip install --quiet --upgrade pip \
        && "$venv/bin/python" -m pip install "rembg[cpu]" \
        || { erro "Falha ao instalar o rembg."; return 1; }

    VENV_PY="$venv/bin/python"
    ok "rembg instalado em $venv"
}

configurar_upscale() {
    titulo "upscale + Real-ESRGAN (script Upscaler)"

    if [[ -x $BIN_USUARIO/upscale && -x $DIR_UPSCALE/tools/realesrgan/linux/realesrgan-ncnn-vulkan ]] && ((FORCE == 0)); then
        ok "upscale já instalado em $DIR_UPSCALE"
        return 0
    fi

    if [[ $ARQ != "x86_64" ]]; then
        aviso "Binários do upscale/Real-ESRGAN só estão disponíveis para x86_64 (detectado: $ARQ)."
        return 1
    fi

    local tmp="$TMP_INST/upscale"
    mkdir -p "$tmp"

    info "Baixando upscale ${VER_UPSCALE}..."
    curl -fsSL --retry 3 -o "$tmp/upscale.tar.gz" \
        "https://github.com/SocketByte/upscale/releases/download/${VER_UPSCALE}/upscale-linux-amd64-${VER_UPSCALE}.tar.gz" \
        || { erro "Falha ao baixar o upscale."; return 1; }
    tar xzf "$tmp/upscale.tar.gz" -C "$tmp" || { erro "Falha ao extrair o upscale."; return 1; }

    mkdir -p "$DIR_UPSCALE"
    install -Dm755 "$tmp/linux/upscale" "$DIR_UPSCALE/upscale"
    rm -rf "$DIR_UPSCALE/tools"
    cp -a "$tmp/linux/tools" "$DIR_UPSCALE/tools"

    info "Baixando realesrgan-ncnn-vulkan (${VER_REALESRGAN})..."
    curl -fsSL --retry 3 -o "$tmp/realesrgan.zip" \
        "https://github.com/xinntao/Real-ESRGAN/releases/download/${VER_REALESRGAN}/${ARQ_REALESRGAN}" \
        || { erro "Falha ao baixar o Real-ESRGAN."; return 1; }
    mkdir -p "$tmp/realesrgan"
    unzip -q -o "$tmp/realesrgan.zip" -d "$tmp/realesrgan" || { erro "Falha ao extrair o Real-ESRGAN."; return 1; }

    local destino="$DIR_UPSCALE/tools/realesrgan/linux"
    mkdir -p "$destino"
    cp -a "$tmp/realesrgan/." "$destino/"
    rm -f "$destino/input.jpg" "$destino/input2.jpg" "$destino/onepiece_demo.mp4"
    chmod 755 "$destino/realesrgan-ncnn-vulkan"

    mkdir -p "$BIN_USUARIO"
    cat > "$BIN_USUARIO/upscale" <<EOF
#!/bin/sh
# Lançador gerado por Scripts-Nautilus: fixa o diretório de ferramentas do upscale
export UPSCALE_TOOLS_DIR="$DIR_UPSCALE/tools"
exec "$DIR_UPSCALE/upscale" "\$@"
EOF
    chmod 755 "$BIN_USUARIO/upscale"

    verificar_vulkan
    if "$BIN_USUARIO/upscale" --help >/dev/null 2>&1; then
        ok "upscale e Real-ESRGAN instalados."
    else
        aviso "upscale instalado, mas não executou corretamente. Verifique o driver Vulkan."
    fi
}

configurar_vtcli() {
    titulo "vt-cli (script de verificação no VirusTotal)"

    if command -v vt >/dev/null 2>&1 && ((FORCE == 0)); then
        ok "vt-cli já instalado: $(command -v vt)"
        return 0
    fi

    if [[ $ARQ != "x86_64" ]]; then
        aviso "O binário do vt-cli só está disponível para x86_64 (detectado: $ARQ)."
        return 1
    fi

    local tmp="$TMP_INST/vt"
    mkdir -p "$tmp"
    info "Baixando vt-cli ${VER_VTCLI}..."
    curl -fsSL --retry 3 -o "$tmp/vt.zip" \
        "https://github.com/VirusTotal/vt-cli/releases/download/${VER_VTCLI}/Linux64.zip" \
        || { erro "Falha ao baixar o vt-cli."; return 1; }
    unzip -q -o "$tmp/vt.zip" -d "$tmp" || { erro "Falha ao extrair o vt-cli."; return 1; }

    install -Dm755 "$tmp/vt" "$BIN_USUARIO/vt" || { erro "Falha ao instalar o vt-cli."; return 1; }
    ok "vt-cli instalado em $BIN_USUARIO/vt"
    if [[ -z ${VT_API_KEY:-} && ! -s $HOME/.config/vt/vt.yml ]]; then
        aviso "vt-cli ainda não está autenticado. Rode: $BIN_USUARIO/vt init"
    fi
}

configurar_dependencias() {
    case $DEPS_MODO in
        nenhum)
            info "Dependências não serão instaladas (--deps nenhum)."
            ;;
        base)
            instalar_pacotes_base
            ;;
        completo)
            instalar_pacotes_base
            configurar_rembg
            configurar_upscale
            configurar_vtcli
            ;;
    esac

    verificar_ferramentas
}

verificar_ferramentas() {
    titulo "Ferramentas disponíveis"
    local cmd faltando=()
    for cmd in zenity ffmpeg file gpg pdftoppm; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '  %s✓%s %s (%s)\n' "$C_OK" "$C_R" "$cmd" "$(command -v "$cmd")"
        else
            printf '  %s✗%s %s\n' "$C_E" "$C_R" "$cmd"
            faltando+=("$cmd")
        fi
    done

    if command -v magick >/dev/null 2>&1; then
        printf '  %s✓%s magick\n' "$C_OK" "$C_R"
    elif command -v convert >/dev/null 2>&1; then
        printf '  %s✓%s convert (ImageMagick 6)\n' "$C_OK" "$C_R"
    else
        printf '  %s✗%s imagemagick\n' "$C_E" "$C_R"
        faltando+=(imagemagick)
    fi

    if command -v upscale >/dev/null 2>&1 || [[ -x $BIN_USUARIO/upscale ]]; then
        printf '  %s✓%s upscale\n' "$C_OK" "$C_R"
    else
        printf '  %s✗%s upscale (necessário para o script Upscaler)\n' "$C_W" "$C_R"
    fi

    if command -v vt >/dev/null 2>&1 || [[ -x $BIN_USUARIO/vt ]]; then
        printf '  %s✓%s vt\n' "$C_OK" "$C_R"
    else
        printf '  %s✗%s vt (necessário para o script Malware-Verify)\n' "$C_W" "$C_R"
    fi

    [[ ${#faltando[@]} -gt 0 ]] && aviso "Ainda faltam: ${faltando[*]}"
    return 0
}

# ------------------------------------------------------------ instalação ----

preparar_destino() {
    local dest=$1
    if [[ -d $dest ]] && [[ -n $(ls -A "$dest" 2>/dev/null) ]] && ((FAZER_BACKUP)); then
        local backup="${dest%/}-backup-$(date +%Y%m%d-%H%M%S)"
        cp -a "$dest" "$backup" && info "Backup do destino anterior: $backup"
    fi
    mkdir -p "$dest"
}

instalar_scripts() {
    local mgr=$1 dest
    dest="$(destino_de "$mgr")"
    titulo "Instalando scripts para $mgr"
    preparar_destino "$dest"

    local cat src base alvo total=0
    for cat in "${CATEGORIAS[@]}"; do
        [[ -d $DIR_REPO/$cat ]] || { aviso "Categoria ausente no repositório: $cat"; continue; }
        for src in "$DIR_REPO/$cat"/*; do
            [[ -f $src ]] || continue
            base="$(basename -- "$src")"
            if [[ $mgr == luciole ]]; then
                # O Luciole não exibe subpastas: nome achatado com prefixo da categoria
                alvo="$dest/$cat - $base"
            else
                mkdir -p "$dest/$cat"
                alvo="$dest/$cat/$base"
            fi
            install -m 755 -- "$src" "$alvo" || { erro "Falha ao copiar $base"; continue; }

            # Os scripts Python precisam apontar para um interpretador com as libs
            if [[ $alvo == *.py ]]; then
                sed -i "1s|^#!.*|#!${VENV_PY:-/usr/bin/env python3}|" "$alvo"
            fi
            ((total++))
        done
    done

    ok "$total scripts instalados em $dest"
    DEST_INSTALADO="$dest"
}

verificar_instalacao() {
    local mgr=$1 dest=$2 problemas=0
    titulo "Verificação ($mgr)"

    local arquivos=()
    if [[ $mgr == luciole ]]; then
        mapfile -t arquivos < <(find "$dest" -maxdepth 1 -type f \( -name '*.sh' -o -name '*.py' \))
    else
        mapfile -t arquivos < <(find "$dest" -mindepth 2 -type f \( -name '*.sh' -o -name '*.py' \))
    fi

    local f
    for f in "${arquivos[@]}"; do
        if [[ ! -x $f ]]; then
            aviso "Sem permissão de execução: $f"
            ((problemas++))
        fi
        if [[ ! -r $f ]]; then
            aviso "Sem permissão de leitura: $f"
            ((problemas++))
        fi
    done

    ((problemas == 0)) && ok "${#arquivos[@]} scripts verificados, nenhum problema."
    return 0
}

reiniciar_gerenciadores() {
    local mgr=$1
    titulo "Aplicando as mudanças"

    if [[ $mgr == nautilus || $mgr == ambos ]]; then
        if pgrep -x nautilus >/dev/null 2>&1; then
            if confirmar "O Nautilus está aberto. Reiniciá-lo agora?"; then
                nautilus -q 2>/dev/null && ok "Nautilus reiniciado."
            else
                info "Feche e abra o Nautilus para ver os scripts."
            fi
        else
            info "Nautilus não está em execução: os scripts já aparecerão ao abri-lo."
        fi
    fi

    if [[ $mgr == luciole || $mgr == ambos ]]; then
        info "No Luciole, reabra o submenu Scripts (ou reinicie o aplicativo) para listar os scripts."
    fi
}

resumo() {
    local mgr=$1 dest=$2
    titulo "Concluído"
    printf '  Gerenciador : %s\n' "$mgr"
    printf '  Destino     : %s\n' "$dest"
    if [[ -n ${VENV_PY:-} ]]; then
        printf '  Python      : %s (rembg)\n' "$VENV_PY"
    fi
    printf '\n'
    if [[ $mgr == nautilus || $mgr == ambos ]]; then
        printf '  Nautilus: clique com o botão direito em um arquivo e escolha %sScripts%s.\n' "$C_B" "$C_R"
    fi
    if [[ $mgr == luciole || $mgr == ambos ]]; then
        printf '  Luciole : botão direito → %sScripts%s (lista plana, prefixada pela categoria).\n' "$C_B" "$C_R"
    fi
    printf '  Autorização do VirusTotal: %svt init%s (só uma vez).\n' "$C_B" "$C_R"
}

# ------------------------------------------------------------------ main ----

main() {
    titulo "Scripts-Nautilus $VERSAO"

    if [[ $SO != Linux ]]; then
        aviso "Este instalador foi feito para Linux (detectado: $SO)."
    fi

    # Perguntas interativas (se não vieram por linha de comando)
    if [[ -z $MANAGER ]]; then
        [[ -t 0 ]] || die "Sem terminal interativo: informe --manager nautilus|luciole|ambos."
        case "$(menu 'Escolha o gerenciador de arquivos:' \
            'Nautilus (GNOME)' \
            'Luciole (Noctalia)' \
            'Ambos')" in
            1) MANAGER=nautilus ;;
            2) MANAGER=luciole ;;
            3) MANAGER=ambos ;;
        esac
    fi

    if [[ -z $DEPS_MODO ]]; then
        [[ -t 0 ]] || die "Sem terminal interativo: informe --deps completo|base|nenhum."
        case "$(menu 'Como configurar as dependências?' \
            'Não instalar nada (apenas copiar os scripts)' \
            'Base: pacotes do sistema (zenity, imagemagick, poppler, ffmpeg, gnupg)' \
            'Completo: base + rembg, upscale/Real-ESRGAN e vt-cli em espaço de usuário')" in
            1) DEPS_MODO=nenhum ;;
            2) DEPS_MODO=base ;;
            3) DEPS_MODO=completo ;;
        esac
    fi

    info "Gerenciador: $MANAGER | Dependências: $DEPS_MODO | Pacotes: $PM"

    if [[ -z $TMP_INST ]]; then
        TMP_INST="$(mktemp -d)" || die "Não foi possível criar diretório temporário."
    fi

    # Ponto de entrada Python para os scripts .py
    VENV_PY=""
    local venv_existente
    venv_existente="$(escolher_venv_rembg)"
    [[ -x $venv_existente/bin/python ]] && VENV_PY="$venv_existente/bin/python"

    configurar_dependencias

    venv_existente="$(escolher_venv_rembg)"
    if [[ -z $VENV_PY && -x $venv_existente/bin/python ]]; then
        VENV_PY="$venv_existente/bin/python"
    fi
    [[ -n $VENV_PY ]] && info "Interpretador dos scripts .py: $VENV_PY"

    local destinos=()
    case $MANAGER in
        nautilus) destinos=("nautilus") ;;
        luciole)  destinos=("luciole") ;;
        ambos)    destinos=("nautilus" "luciole") ;;
    esac

    local mgr ultimo=""
    DEST_INSTALADO=""
    for mgr in "${destinos[@]}"; do
        instalar_scripts "$mgr"
        ultimo="$DEST_INSTALADO"
        verificar_instalacao "$mgr" "$ultimo"
    done

    reiniciar_gerenciadores "$MANAGER"
    resumo "$MANAGER" "$ultimo"
}

main "$@"
