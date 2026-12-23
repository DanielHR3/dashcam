#!/bin/zsh
export PATH="$HOME/homebrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "${0:A:h}" && python3 dashcam.py respaldar
echo; read "?Presiona Enter para cerrar"
