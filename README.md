# Scripts-Nautilus

Scripts de menu de contexto para o **Nautilus** (GNOME) e para o **Luciole** (Noctalia).
Os mesmos arquivos funcionam nos dois gerenciadores — o instalador adapta o formato de cada um.

## Funcionalidades

- 16 scripts organizados em 6 categorias: Áudio, Criptografia, Imagens, PDF, Segurança e Vídeos.
- Instalador único que **pergunta o gerenciador de destino** (Nautilus, Luciole ou ambos)
  e **configura as dependências** em três níveis.
- Funciona igual nos dois gerenciadores: os scripts leem `$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS`
  e, quando ela não existe (Luciole), usam os caminhos recebidos como argumentos.
- Backup automático da pasta de scripts antes de sobrescrever.
- Verificação de permissões ao final da instalação.

## Instalação

```bash
git clone https://github.com/HOkket/Scripts-Nautilus
cd Scripts-Nautilus
./instal.sh
```

Sem argumentos, o instalador pergunta:

```
Escolha o gerenciador de arquivos:
  1) Nautilus (GNOME)
  2) Luciole (Noctalia)
  3) Ambos

Como configurar as dependências?
  1) Não instalar nada (apenas copiar os scripts)
  2) Base: pacotes do sistema (zenity, imagemagick, poppler, ffmpeg, gnupg)
  3) Completo: base + rembg, upscale/Real-ESRGAN e vt-cli em espaço de usuário
```

### Opções de linha de comando

| Opção | Descrição |
| --- | --- |
| `-m, --manager nautilus\|luciole\|ambos` | gerenciador(es) de destino |
| `-d, --deps completo\|base\|nenhum` | nível de configuração de dependências |
| `-y, --yes` | não pedir confirmação |
| `-f, --force` | reinstalar os extras de usuário mesmo se já existirem |
| `--dest DIR` | instalar em outra pasta (avançado; não use com `ambos`) |
| `--sem-backup` | não salvar backup do destino |
| `-h, --help` | mostra a ajuda |

Exemplos:

```bash
# instalar só no Luciole, já configurando tudo
./instal.sh --manager luciole --deps completo --yes

# instalar nos dois sem mexer em pacotes
./instal.sh -m ambos -d nenhum

# apenas copiar os scripts para o Nautilus
./instal.sh -m nautilus -d nenhum
```

## O que o instalador faz

1. **Pacotes do sistema** (nível *base*), detectando a distribuição:

   | Distro | Gerenciador | Pacotes |
   | --- | --- | --- |
   | Arch | `pacman` | `zenity imagemagick poppler ffmpeg gnupg python-pillow curl unzip` |
   | Debian/Ubuntu | `apt` | `zenity imagemagick poppler-utils ffmpeg gnupg python3-pil python3-venv curl unzip` |
   | Fedora | `dnf` | `zenity ImageMagick poppler-utils ffmpeg-free gnupg2 python3-pillow curl unzip` |
   | openSUSE | `zypper` | `zenity ImageMagick poppler-tools ffmpeg gpg2 python3-Pillow curl unzip` |

   Só instala o que estiver faltando, e sempre pede confirmação antes de usar `sudo`.

2. **Extras em espaço de usuário** (nível *completo*, sem `sudo`):

   | Ferramenta | Onde fica | Usada por |
   | --- | --- | --- |
   | `rembg` (venv Python) | `~/.local/share/scripts-nautilus/rembg-venv` (reaproveita `~/.local/share/luciole/venvs/rembg` se já existir) | `Imagens/signaturs.py` |
   | `upscale` + Real-ESRGAN | `~/.local/share/upscale` e lançador em `~/.local/bin/upscale` | `Imagens/Upscaler.sh` |
   | `vt-cli` | `~/.local/bin/vt` | `Segurança/Malware-Verify.sh` |

3. **Cópia dos scripts**, respeitando o formato de cada gerenciador:

   | Gerenciador | Destino | Formato |
   | --- | --- | --- |
   | Nautilus | `~/.local/share/nautilus/scripts/` | subpastas por categoria (viram submenus) |
   | Luciole | `~/.local/share/luciole/scripts/` | lista plana, nomes prefixados: `Imagens - Converter para JPG.sh` |

   O Luciole **não exibe subpastas** de scripts, por isso o instalador achata a estrutura e
   prefixa cada nome com a categoria. Os scripts Python têm o *shebang* apontado para o
   interpretador correto (o venv do rembg, quando disponível).

4. **Backup e verificação**: a pasta de destino anterior é copiada para
   `<destino>-backup-AAAAMMDD-HHMMSS` e, ao final, todos os scripts são checados
   (permissão de execução e de leitura).

## Dependências por script

| Script | Dependências |
| --- | --- |
| `Audio/Converter para MP3.sh` | `ffmpeg`, `zenity` |
| `Criptografia/Criptografar (AES256).sh` | `gnupg`, `zenity` |
| `Criptografia/Descriptografar (AES256).sh` | `gnupg`, `zenity` |
| `Imagens/Converter para JPG.sh` | ImageMagick (`magick` ou `convert`), `zenity` |
| `Imagens/Converter para PNG.sh` | ImageMagick, `zenity` |
| `Imagens/Redimencionador.py` | `python3` + Pillow, `zenity` |
| `Imagens/signaturs.py` | venv com `rembg` + ImageMagick |
| `Imagens/Upscaler.sh` | `upscale` + `realesrgan-ncnn-vulkan` + driver Vulkan |
| `PDF/Criação de PDF.sh` | ImageMagick, `zenity` |
| `PDF/Extrair paginas do PDF.sh` | `poppler` (`pdftoppm`), `zenity` |
| `Segurança/Hash_verify.sh` | `coreutils` (sha1sum/sha256sum/md5sum), `zenity` |
| `Segurança/Malware-Verify.sh` | `vt-cli` + chave de API do VirusTotal |
| `Videos/*.sh` | `ffmpeg`, `zenity` |

Depois de instalar o `vt-cli`, autentique uma única vez:

```bash
vt init            # ou export VT_API_KEY="sua_chave"
```

## Instalação manual

### Nautilus

```bash
cp -r Audio Criptografia Imagens PDF Segurança Videos ~/.local/share/nautilus/scripts/
find ~/.local/share/nautilus/scripts -type f -exec chmod +x {} +
nautilus -q
```

### Luciole

O Luciole só lista arquivos **no primeiro nível** da pasta e ignora subpastas:

```bash
dest="$HOME/.local/share/luciole/scripts"
mkdir -p "$dest"
for cat in Audio Criptografia Imagens PDF Segurança Videos; do
    for f in "$cat"/*; do
        install -m 755 "$f" "$dest/$cat - $(basename "$f")"
    done
done
```

Depois reabra o submenu **Scripts** no Luciole.

## Como usar

- **Nautilus**: clique com o botão direito em um arquivo/pasta → **Scripts** → escolha a categoria e o script.
- **Luciole**: clique com o botão direito → **Scripts** → escolha o script (lista plana).

## Problemas comuns

- **Nada aparece no Luciole**: confira se os scripts estão diretamente em
  `~/.local/share/luciole/scripts/` (subpastas são ignoradas), se são executáveis e se não
  começam com ponto. O instalador já faz isso.
- **"Nenhum arquivo selecionado"**: o script foi aberto pelo menu de fundo (sem seleção).
  Selecione os arquivos primeiro.
- **Upscaler falha**: verifique o driver Vulkan (`/usr/share/vulkan/icd.d/*.json`).
- **signaturs.py reclama do rembg**: rode `./instal.sh -d completo` para criar o venv.

## Contribuição

Contribuições são bem-vindas! Abra uma issue ou envie um pull request.

## Licença

Este projeto está licenciado sob a [MIT License](LICENSE).
