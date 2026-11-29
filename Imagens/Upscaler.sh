#!/bin/bash

# --- compatibilidade Luciole: os caminhos chegam como argumentos ---
if [ "$#" -gt 0 ] && [ -z "${NAUTILUS_SCRIPT_SELECTED_FILE_PATHS:-}" ]; then
    NAUTILUS_SCRIPT_SELECTED_FILE_PATHS="$(printf '%s\n' "$@")"
    export NAUTILUS_SCRIPT_SELECTED_FILE_PATHS
fi

# Captura os arquivos selecionados no Nautilus (separados por quebra de linha)
# O readarray -t remove automaticamente a quebra de linha de cada item
readarray -t FILES <<<"$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS"

# O binário pode estar em ~/.local/bin (fora do PATH de alguns lançadores)
export PATH="$HOME/.local/bin:$PATH"

# Verifica a dependência antes de processar
if ! command -v upscale >/dev/null 2>&1; then
    zenity --error \
        --title="❌ Upscaler ❌" \
        --text="O comando 'upscale' não foi encontrado.\nNo repositório Scripts-Nautilus, rode:\n./instal.sh --deps completo"
    exit 1
fi

# Variáveis para controle de sucesso/erro
success_count=0
error_count=0

# Itera sobre cada arquivo
for file in "${FILES[@]}"; do
    # Remove espaços em branco extras nas pontas (opcional, mas mantido por segurança)
    file=$(echo "$file" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

    # Pula se o caminho estiver vazio
    if [ -z "$file" ]; then
        continue
    fi

    # Verifica se o arquivo selecionado existe e é uma imagem
    if [ -f "$file" ] && file --mime-type "$file" | grep -qE 'image/'; then

        # Mantém a extensão de origem: imagens com transparência (alfa) precisam
        # continuar em PNG, e o upscale troca .jpg por .png nesse caso.
        ext="${file##*.}"
        ext="${ext,,}"
        case "$ext" in
            png|jpg|jpeg|webp|bmp|tif|tiff) ;;
            *) ext="png" ;;
        esac
        saida="${file%.*}-upscaling.$ext"

        # O adaptador realesrgan faz upscale fixo de 4x
        if upscale image -i "$file" -o "$saida" -a realesrgan -m normal -s 4 -q 3; then
            ((success_count++))
        else
            ((error_count++))
        fi
    else
        # Incrementa o contador de erro se não for uma imagem válida
        ((error_count++))
    fi
done

# Exibe o feedback final ao usuário fora do loop (evita spam de janelas)
if [ "$success_count" -gt 0 ] && [ "$error_count" -eq 0 ]; then
    zenity --info \
        --title="✅ Upscaler ✅" \
        --text="Sucesso! $success_count imagem(ns) foram processada(s)."
elif [ "$success_count" -gt 0 ] && [ "$error_count" -gt 0 ]; then
    zenity --warning \
        --title="⚠️ Upscaler Concluído com Avisos ⚠️" \
        --text="Processadas: $success_count imagem(ns).\nFalhas/Ignorados: $error_count arquivo(s)."
elif [ "$error_count" -gt 0 ]; then
    zenity --error \
        --title="❌ Upscaler falhou! ❌" \
        --text="Nenhum arquivo válido de imagem foi encontrado."
fi
