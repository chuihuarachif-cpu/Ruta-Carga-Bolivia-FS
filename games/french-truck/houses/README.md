# Casas modulares

Los diez scripts Python proceden de los HTML que entregó el propietario el 23 de noviembre de 2026. Cada estilo conserva su geometría y sus cinco niveles. El propietario no declaró una licencia independiente de redistribución.

El catálogo contiene 70 GLB: los diez estilos originales y cuatro estilos suburbanos añadidos al final, con cinco niveles cada uno. Los nuevos modelos son geometría y materiales originales procedurales del proyecto, sin recursos de terceros ni licencia independiente de redistribución declarada. Cada archivo conserva la escala de un metro por unidad y el frente +Z en Godot. El exportador combina las piezas estáticas conservando sus materiales. El importador de Godot genera LOD y mallas de sombras. La ruleta carga los niveles 1 y 5 del estilo en pantalla. La partida instancia el nivel guardado y genera por separado la cimentación y el estacionamiento.

Para regenerar los modelos desde la raíz del repositorio:

```bash
blender -b --python-exit-code 1 --python games/french-truck/houses/export_models.py
godot --headless --path . --import
```
