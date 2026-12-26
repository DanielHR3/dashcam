#!/bin/zsh
# Compila el programa para la Mac. Luego: ./estereo revisar | leer | cambiar
cd "${0:h}" && xcrun swift build -c release && cp .build/release/estereo estereo
