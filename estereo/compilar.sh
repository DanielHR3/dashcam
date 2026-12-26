#!/bin/zsh
# Compila el programa para la Mac y lo deja en ./pioneer
cd "${0:h}" && xcrun swift build -c release && cp .build/release/estereo pioneer
