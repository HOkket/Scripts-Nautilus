#!/usr/bin/env python3

# --- compatibilidade Luciole: os caminhos chegam como argumentos ---
import os as _os, sys as _sys
if len(_sys.argv) > 1 and not _os.environ.get("NAUTILUS_SCRIPT_SELECTED_FILE_PATHS"):
    _os.environ["NAUTILUS_SCRIPT_SELECTED_FILE_PATHS"] = "\n".join(_sys.argv[1:])

# --- garante um interpretador que tenha o rembg instalado ---
# Se o gerenciador ignorar o shebang e rodar com o python3 do sistema
# (sem o rembg), reexecuta o script com o venv correto.
# Evita o erro "Não foi possível carregar o modelo isnet-general-use:
# No module named 'rembg'".
try:
    import rembg as _rembg_chk  # noqa: F401
except ImportError:
    _xdg = _os.environ.get("XDG_DATA_HOME", _os.path.expanduser("~/.local/share"))
    _candidatos = [
        _os.path.join(_xdg, "luciole/venvs/rembg/bin/python"),
        _os.path.join(_xdg, "scripts-nautilus/rembg-venv/bin/python"),
        _os.path.expanduser("~/Documentos/my_rembg/venv/bin/python"),
    ]
    for _python in _candidatos:
        if _os.path.isfile(_python):
            _os.execv(_python, [_python, _os.path.abspath(__file__)] + _sys.argv[1:])
    print(
        "rembg não encontrado: nenhum venv válido em " + ", ".join(_candidatos),
        file=_sys.stderr,
    )
    raise SystemExit(1)

# Programa para tratamento de arquivos de assinatura
# Remove o fundo (rembg / modelo isnet-general-use) e converte para preto e branco
# transparente usando o ImageMagick 7 ("magick").
# Dependências: venv com rembg (instalado pelo instal.sh)  +  imagemagick

import os
import shutil
import subprocess
import sys


def enviar_notificacao(titulo, mensagem="Cartorio..."):
    """Envia uma notificação visual para o sistema desktop."""
    if shutil.which("notify-send"):
        subprocess.run(
            ["notify-send", "--app-name", "Cartorio", "--expire-time", "5000", titulo, mensagem],
            check=False,
        )
    else:
        print(f"{titulo}: {mensagem}", file=sys.stderr)


def arquivos_selecionados():
    """Caminhos vindos do gerenciador de arquivos (Nautilus ou Luciole)."""
    bruto = os.environ.get("NAUTILUS_SCRIPT_SELECTED_FILE_PATHS", "")
    if not bruto.strip():
        bruto = "\n".join(sys.argv[1:])
    return [caminho for caminho in bruto.strip().split("\n") if caminho.strip()]


def main():
    # 1. Modelo do rembg (pode ser trocado por variável de ambiente)
    nome_do_modelo = os.environ.get("REMBG_MODEL", "isnet-general-use")

    # 2. Carrega a sessão de IA uma única vez (CPU; o venv não tem CUDA)
    try:
        from rembg import new_session, remove
        sessao_ia = new_session(nome_do_modelo)
    except Exception as erro:
        enviar_notificacao(
            "Erro no Script", f"Não foi possível carregar o modelo {nome_do_modelo}: {erro}"
        )
        return 1

    # 3. Captura os arquivos selecionados
    lista_arquivos = arquivos_selecionados()
    if not lista_arquivos:
        enviar_notificacao("Assinaturas", "Nenhum arquivo selecionado.")
        return 1

    # ImageMagick 7 usa "magick"; a série 6 usa "convert"
    magick = shutil.which("magick") or shutil.which("convert")
    if not magick:
        enviar_notificacao("Erro no Script", "ImageMagick não encontrado. Instale o pacote 'imagemagick'.")
        return 1

    sucessos = 0
    falhas = 0

    # 4. Processa cada arquivo selecionado
    for caminho in lista_arquivos:
        if not os.path.isfile(caminho):
            continue

        nome_base, _ = os.path.splitext(caminho)
        caminho_saida = f"{nome_base}-modificado.png"

        try:
            # 4.1 Remove o fundo com o rembg
            with open(caminho, "rb") as origem:
                dados = origem.read()
            with open(caminho_saida, "wb") as saida:
                saida.write(remove(dados, session=sessao_ia))

            # 4.2 ImageMagick: fundo branco -> transparente, recorte e preto e branco
            subprocess.run(
                [
                    magick,
                    caminho_saida,
                    "-transparent",
                    "white",
                    "-trim",
                    "+repage",
                    "-modulate",
                    "0,0,100",
                    caminho_saida,
                ],
                check=True,
                capture_output=True,
                text=True,
            )
            sucessos += 1
        except subprocess.CalledProcessError as erro:
            detalhe = (erro.stderr or b"")
            if isinstance(detalhe, bytes):
                detalhe = detalhe.decode("utf-8", "replace")
            enviar_notificacao("Erro ao processar", f"{os.path.basename(caminho)}: {detalhe[:300]}")
            falhas += 1
        except Exception:
            enviar_notificacao("Erro no Script", f"Falha ao processar: {os.path.basename(caminho)}")
            falhas += 1

    if sucessos:
        enviar_notificacao("Cartorio", f"{sucessos} assinatura(s) processada(s).")
    if falhas:
        enviar_notificacao("Cartorio", f"{falhas} arquivo(s) com falha.")
    return 0 if sucessos or not falhas else 1


if __name__ == "__main__":
    enviar_notificacao("Cartorio", "Processamento iniciado...")
    sys.exit(main())
