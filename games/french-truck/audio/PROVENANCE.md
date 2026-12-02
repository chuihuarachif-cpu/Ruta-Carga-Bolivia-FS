# Procedencia y licencia del audio

Todo el audio de `games/french-truck/audio/` es **original, creado para este proyecto y propiedad del proyecto**.
Se genera por completo con los scripts de esta carpeta (numpy, scipy y ffmpeg/libvorbis): osciladores,
ruido filtrado, modulación FM y envolventes. **No se ha usado ninguna muestra, biblioteca de sonidos ni
grabación de terceros**, así que no hay licencias externas que atribuir. Para regenerar:

```
cd games/french-truck/audio
python3 synthesize_diesel.py          # motor, frenos, aire, bocina, cambio, pinchazo, enganche (originales)
python3 synthesize_truck_extra.py     # capa de aceleración, bocinas, suspensión, rodadura, arranque/parada, accidentes
python3 synthesize_ambient.py         # camas de ambiente y disparos meteorológicos / de peaje
```

Las semillas son fijas, pero la codificación Vorbis puede variar un poco entre versiones de ffmpeg; los `.ogg`
versionados son la referencia. `synth_lib.py` reúne el escritor OGG y el generador de ruido periódico.

Los bucles son periódicos por construcción: el ruido se forma por FFT sobre exactamente N muestras, los tonos
usan frecuencias enteras (o fase ajustada a un número entero de ciclos) y los eventos sueltos (gorjeos, ladridos,
coches) se suman de forma circular, de modo que el final enlaza con el principio sin salto.

## Motor, frenos y efectos del camión (`synthesize_diesel.py`, 24 kHz mono, 1 s los bucles)

| Archivo | Descripción / síntesis |
|---|---|
| `american_low/mid/high.ogg`, `european_*`, `rigid_*` | Bucles de motor de seis cilindros a 630/1120/1750 rpm: armónicos de la frecuencia de encendido, tren de válvulas, ruido de aire y tableteo de inyectores; tres familias con distinto carácter. |
| `turbo.ogg` | Silbido de turbo: tonos enteros con ligera modulación más ruido de banda. |
| `compression.ogg`, `jake_high.ogg` | Freno motor nivel I y II: trenes de pulsos de banda ancha con cola tonal. |
| `jake_on.ogg`, `jake_off.ogg` | Clic mecánico del interruptor del freno motor. |
| `brake_hiss.ogg`, `squeal.ogg`, `air.ogg` | Siseo de aire del freno, chirrido de pastillas, descarga de aire al soltar. |
| `park_on.ogg`, `park_off.ogg` | Freno de mano: golpe y descarga; llenado y pestillo. |
| `blowoff.ogg`, `shift.ogg`, `puncture.ogg`, `horn.ogg`, `hitch_click.ogg` | Válvula de alivio del turbo, golpe del cambio, pinchazo, bocina de dos tonos, clic del enganche. |

## Camión y accidentes nuevos (`synthesize_truck_extra.py`)

| Archivo | Descripción / síntesis |
|---|---|
| `growl.ogg` | Capa de aceleración (bucle de 1 s a 42 Hz de encendido): armónicos 1-13 con patrón de seis cilindros, ruido 90-480 Hz por explosión, saturación `tanh`. |
| `horn_american.ogg` | Acorde grave de cuatro tonos (196/247/294/392 Hz) con armónicos y batido, saturado y con resonancia de cuerno. |
| `horn_european.ogg` | Dos tonos 418 + 524 Hz (4:5) con batido de 2,4 Hz. |
| `shift_psst.ogg` | Válvula de aire del cambio: clic resonante, soplido que cae de agudo a medio, golpecito grave. |
| `suspension_creak.ogg` | Crujido de ballestas: tren de pulsos de rozamiento de frecuencia variable a través de resonadores. |
| `suspension_thump.ogg` | Golpe de tope: seno grave que cae, ruido breve, cascabeleo metálico (resonadores) y rebote. |
| `tyre_asphalt.ogg`, `tyre_gravel.ogg` | Rodadura (bucles de 4 s): ruido de banda y tonos de la banda de rodadura / impulsos granulares densos y piedras grandes. |
| `hitch_clunk.ogg` | Acople del semirremolque: golpe grave, campana metálica y cierre de pestillo. |
| `engine_start.ogg` | Motor de arranque con compresiones, encendido irregular que acelera y entrada del ralentí. |
| `engine_stop.ogg` | Explosiones que se espacian y se apagan, bandazo, soplido de aire y tictac del escape. |
| `crash.ogg` (32 kHz) | Choque de chapa ~1,25 s: impacto grave, ráfaga de ruido, 7 modos metálicos, ~130 golpecitos de arrugado y raspado. |
| `glass.ogg` (32 kHz) | Cristal ~1,7 s: chasquido, panel resonante, ~480 fragmentos agudos amortiguados y trozos grandes. |
| `siren.ogg` | Sirena de policía «wail» de 4 s en bucle exacto: barrido 650-1450 Hz, armónicos impares, fase cerrada a un número entero de ciclos. |
| `siren_ambulance.ogg` | Ambulancia de dos tonos (960/765 Hz cada 0,55 s) en bucle exacto de 4,4 s. |

## Ambiente (`synthesize_ambient.py`, 22,05 kHz mono, Ogg Vorbis q4)

| Archivo | Descripción / síntesis |
|---|---|
| `wind_light.ogg` (12 s) | Viento suave: ruido modulado con ráfagas lentas y silbido de banda estrecha. |
| `wind_strong.ogg` (14 s) | Viento del altiplano: más grave, ráfagas fuertes, silbido y siseo agudo. |
| `desert.ogg` (14 s) | Salar/desierto: casi silencio, ráfagas lejanas y siseo de arena. |
| `rain_light.ogg`, `rain_heavy.ogg` (12 s) | Lluvia: siseo de banda + miles de gotas (impulsos de Poisson por resonadores) + gotas grandes graves. |
| `thunder_1.ogg` (7 s), `thunder_2.ogg` (9 s) | Disparos: chasquido de banda ancha y retumbo de tres capas de ruido grave con rodamientos; el segundo, más lejano. |
| `river.ogg` (14 s) | Corriente: ruido con inclinación espectral, rugido grave y burbujas (barridos FM cortos). |
| `forest_day.ogg`, `jungle_day.ogg` (16 s) | Aves con gorjeos FM (silbidos, trinos, dos notas, gorjeo, paloma, loro), siseo de hojas, cigarras y ranas. |
| `night_insects.ogg` (14 s) | Grillos (grupos de pulsos de 3,6-5,2 kHz), sapos (pulsos a 32 Hz con armónicos) y ranas arbóreas. |
| `city_traffic.ogg` (16 s) | Rumor grave, ralentís y pasos de coches (ruido filtrado con envolvente), bocinazos lejanos. |
| `town.ogg` (16 s) | Murmullo de voces lejanas (fuente armónica con formantes por sílaba, sin texto) y ladridos sintetizados. |
| `fuel_station.ogg` (10 s) | Zumbido de bomba (100 Hz y armónicos), contador de la bomba (tictac) y golpes de pistola. |
| `toll_booth.ogg` (4,6 s) | Disparo: dos pitidos, motor de la barrera subiendo y golpe de tope. |

No se ha generado un mugido de ganado: la síntesis no resultó convincente sin muestras, así que se omitió.

## Uso en el juego

* `diesel_audio.gd`: bucles y disparos del camión (bus `Motor`).
* `ambient_audio.gd`: camas del ambiente (bus `Ambiente`, volumen en Opciones).
* Los archivos `*.ogg.import` los genera Godot al importar.
