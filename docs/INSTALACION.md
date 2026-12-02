# Instalación y pruebas / Installation and tests

## Escritorio / Desktop

Instala Godot 4.7.2 y abre `project.godot` desde el gestor de proyectos. Espera a que importe los recursos y pulsa **F5**. El paquete de código contiene los modelos y sonidos necesarios para jugar. Blender y Python sirven para regenerar recursos editables.

Install Godot 4.7.2 and open `project.godot` from the project manager. Wait for the import and press **F5**. The source distribution contains the models and sounds required to play. Blender and Python are used to regenerate editable assets.

## Android

El APK público se compiló a partir de este árbol para ARM64. Comprueba su SHA-256 con el archivo publicado junto al APK. Usa una firma de depuración. Android exigirá la misma firma para actualizar una instalación anterior.

The public ARM64 APK was built from this source tree. Verify its SHA-256 against the file published alongside the APK. It uses a debug signature. Android requires the same signing key to upgrade an existing installation.

Instala las plantillas de exportación correspondientes a Godot 4.7.2, el JDK, Android SDK Platform-Tools y Build-Tools. Configura las rutas del SDK desde el editor y selecciona el preset **Android**. Para una compilación de distribución, configura tu propio almacén de claves fuera del repositorio. Una actualización sobre la instalación anterior requiere la misma clave de firma.

Install the export templates for Godot 4.7.2, the JDK, Android SDK Platform-Tools and Build-Tools. Configure the SDK paths in the editor and select the **Android** preset. Configure a distribution signing key outside the repository. Upgrading an existing installation requires the same signing key.

```sh
mkdir -p build
godot --headless --path . --import
godot --headless --path . --export-debug Android build/ruta-de-carga-bolivia-0.15.0-debug.apk
```

## Pruebas / Tests

Ejecuta desde la raíz, en un entorno Bash, con un directorio de guardado temporal para cada prueba. Run from the project root in Bash, using an isolated save directory for each test.

```bash
godot --headless --path . --import
set -e
for test in games/french-truck/tests/*_check.gd; do
  (
    save_dir=$(mktemp -d)
    trap 'rm -r "$save_dir"' EXIT
    args=()
    case "$(basename "$test")" in
      base_check.gd|career_check.gd|route_check.gd|startup_check.gd|trailer_check.gd|physics_check.gd|walk_check.gd)
        args=(--fixed-fps 60) ;;
      smooth_check.gd)
        args=(--fixed-fps 144) ;;
    esac
    XDG_DATA_HOME="$save_dir" godot --headless --path . "${args[@]}" --script "res://$test"
  )
done
```
