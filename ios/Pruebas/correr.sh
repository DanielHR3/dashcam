#!/bin/zsh
# Pruebas de la lógica en la Mac, contra una cámara simulada en 127.0.0.1. No toca la cámara real.
cd "${0:h}" || exit 1
t=$(mktemp -d); a=../Dashcam
xcrun --sdk macosx swiftc main.swift $a/{Vigia,Estereo,Tarjeta}.swift -o $t/logica || exit 1
xcrun --sdk macosx swiftc velocidad.swift $a/Velocimetro.swift -o $t/velocidad || exit 1
xcrun --sdk macosx swiftc ../../estereo/{Pioneer,Enlace,prueba}.swift -o $t/estereo || exit 1
python3 camara_simulada.py >/dev/null & c=$!
trap "kill $c" EXIT
sleep 1; cd $t; ./logica; ./velocidad; ./estereo
