#!/bin/zsh
# Pruebas en la Mac, contra una cámara simulada en 127.0.0.1 y un estéreo simulado. No toca los reales.
cd "${0:h}" || exit 1
t=$(mktemp -d); a=../Dashcam
xcrun --sdk macosx swiftc main.swift $a/{Vigia,Estereo,Tarjeta}.swift -o $t/logica & l=$!
xcrun --sdk macosx swiftc velocidad.swift $a/Velocimetro.swift -o $t/velocidad & v=$!
xcrun swift test --package-path ../../estereo >$t/estereo.txt 2>&1 & e=$!
wait $l && wait $v || exit 1
python3 camara_simulada.py >/dev/null & c=$!
trap "kill $c" EXIT
sleep 1; cd $t; mal=0
./logica || mal=1; ./velocidad || mal=1
wait $e || mal=1; grep -E "error:|Executed" $t/estereo.txt | tail -20
exit $mal
