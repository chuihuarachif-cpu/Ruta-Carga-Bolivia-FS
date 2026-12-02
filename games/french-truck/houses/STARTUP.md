# Inicio y propiedad

Desde el menú inicial puedes editar tu perfil, alquilar un primer conjunto y elegir uno de diez estilos de casa. La ruleta muestra el primer nivel y la vista previa del quinto. El mapa permite consultar las 112 provincias y fijar la base en cualquiera de las 34 localidades conectadas por carretera.

Al llegar ves tu casa desde la altura de los ojos, con el acceso al estacionamiento a mano derecha. Desde allí puedes abrir **Trabajos** o **Rentar camión y remolque**. La tarifa de alquiler y los encargos usan la carrera existente. El equipo alquilado se estaciona en la base.

En el menú de alquiler puedes comprar mejoras de casa hasta el nivel 5. La partida conserva el estilo, el nivel y la ubicación de la base al reiniciar. Las bases anteriores conservan sus modelos y sus niveles. La mejora seleccionada también se ve desde el corredor cuando el viaje empieza o termina en casa.

Después de importar el proyecto, ejecuta la prueba de arranque con un guardado aislado:

```bash
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 \
  --script res://games/french-truck/tests/startup_check.gd
```
