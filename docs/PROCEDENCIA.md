# Procedencia de código y recursos

La versión 0.15.0 se extrajo de la revisión `62c1f339500d7e1b2a6067a3981ccff72be0b90a` del proyecto de origen. Se conservaron las rutas internas que usa Godot, el perfil `french-truck` y el formato de guardado. El proyecto arranca en `games/french-truck/Prototype.tscn`.

| Material | Procedencia y permiso |
| --- | --- |
| Código, escenas, shaders y pruebas | Materiales propios del proyecto, publicados con autorización del titular. Del código compartido se incluyen el cargador de perfiles de Apex Core y el estado de conducción de `ArcadeCar`. El solver horizontal deriva de Racing FS, del mismo titular. |
| Modelos GLB de camiones y cargas | Geometría y materiales originales de los generadores de Blender en `vehicles/american`, `vehicles/european` y `vehicles/trailers`. Algunos helpers derivan de [AnyMachine](https://github.com/apekshik/anymachine), de Apekshik Panigrahi, bajo [MIT](licenses/AnyMachine-MIT.txt). |
| Casas, terreno, vegetación y texturas | Geometría y materiales procedurales del proyecto. Consulta [Casas modulares](../games/french-truck/houses/README.md) y los generadores de `world/assets`. |
| Audio | Síntesis original del proyecto sin muestras externas. El [inventario de audio](../games/french-truck/audio/PROVENANCE.md) incluye los generadores y explica cómo reproducirlo. |
| Tipografía | Orbitron Bold y Rajdhani SemiBold bajo SIL Open Font License 1.1. Se conservan los avisos de [Orbitron](licenses/orbitron-OFL.txt) y [Rajdhani](licenses/rajdhani-OFL.txt). |
| Contorno nacional | `bolivia_outline.json` usa datos de [Natural Earth](https://www.naturalearthdata.com/about/terms-of-use/), de dominio público. |
| Departamentos | `departamentos.json` simplifica datos de GeoBolivia vía [geoBoundaries](https://www.geoboundaries.org/api/current/gbOpen/BOL/ADM1/), cuyo registro indica dominio público. |
| Provincias | `provinces.json` simplifica límites publicados por OCHA/HDX en [Bolivia Administrative Boundaries](https://data.humdata.org/dataset/cod-ab-bol), bajo [CC BY 3.0 IGO](https://creativecommons.org/licenses/by/3.0/igo/). |
| Red vial y distancias | `corridors.json` es una base derivada bajo [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). © [Colaboradores de OpenStreetMap](https://www.openstreetmap.org/copyright). Los trazados y distancias se calcularon con [OSRM](https://project-osrm.org/) y se contrastaron con el [mapa de la ABC](https://www.abc.gob.bo/wp-content/uploads/2025/10/Mapa-Oficial-2025_compressed.pdf). |

Los camiones de ambientación en paradores y patios usan las carrocerías originales Frontera y Boreal y ruedas procedurales. Se excluyeron los modelos y texturas Higgsfield/Tripo por falta de verificación de sus condiciones de redistribución, además de los medios aportados como referencia visual.

El APK de origen exportó recursos del monorepo, incluidos archivos de Racing y Flight, y contiene los modelos Higgsfield/Tripo. Se excluye ese binario. El preset Android de este repositorio exporta el proyecto independiente.

El APK de esta versión incluye el runtime oficial de Godot 4.7.2. Consulta [la licencia MIT de Godot](licenses/Godot-MIT.txt) y [los avisos de sus componentes](licenses/Godot-COPYRIGHT.txt).

## Licencia del código propio

El titular aprobó la licencia [MIT](../LICENSE) para el código propio de este repositorio. No se sustituyen las licencias ni atribuciones de terceros. Los recursos artísticos originales, audio, marcas y datos quedan fuera de esta concesión; la licencia CC BY 4.0 para recursos originales continúa como propuesta pendiente. Véase [alcance](PROPUESTA-LICENCIA.md).
