#!/bin/bash

# --- compatibilidade Luciole: os caminhos chegam como argumentos ---
if [ "$#" -gt 0 ] && [ -z "${NAUTILUS_SCRIPT_SELECTED_FILE_PATHS:-}" ]; then
    NAUTILUS_SCRIPT_SELECTED_FILE_PATHS="$(printf '%s\n' "$@")"
    export NAUTILUS_SCRIPT_SELECTED_FILE_PATHS
fi

# ImageMagick 7 expõe o comando "magick"; a série 6 expõe "convert"
if command -v magick >/dev/null 2>&1; then
    MAGICK=magick
elif command -v convert >/dev/null 2>&1; then
    MAGICK=convert
else
    zenity --error --title="Erro" \
        --text="ImageMagick não encontrado. Instale o pacote 'imagemagick' e tente novamente."
    exit 1
fi

#Captura o arquivo selecionado no nautilus
readarray FILENAME <<< "$(echo -e "$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS" | sed -e 's/\r//g')"

# Itera sobre cada arquivo
for file in "${FILENAME[@]}"; do
    # Certifica-se de que o nome do arquivo não está vazio, 
    # e remove qualquer espaço em branco de liderança/final que possa ter sobrado.
    file="$(echo -e "${file}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [ -z "$file" ]; then
        continue # Pula se o caminho estiver vazio
    fi

    #Verifica se o arquivo selecionado e uma imagem
    file=$(echo "$file" | tr -d $'\n')
    if file "$file" | grep -qE 'image|bitmap'; then
        "$MAGICK" "$file" "${file%.*}-converted.png" #converte e imagem para png
        zenity --info \
            --title="✅ Conversor ✅" \
            --text="O arquivo foi convertido para PNG."
    else
        zenity --error \
            --title="Conversor falhou!" \
            --text="O arquivo fornecido não é uma imagem valida!" #Informa que o arquivo fornecido não e valido para a operação
        #notify-send "Erro" "O arquivo $file não é uma imagem." --app-name="Conversor"
        #exit 1
    fi

done
