# Revisión de carga y terminal

El log de la sesión revisada muestra cachés correctas de mapa, edificios e
infraestructura. No se encontró una descarga repetida ni reconstrucción de
los 5513 planes geométricos en ese arranque. Sí había muchas trazas de huesos,
peatones y basureros ligadas al modo de capturas, y recuperación de vehículos
bloqueados. Reducir las trazas no arregla por sí solo esos bloqueos de tráfico.

## Cambios

- `-Controls` y `-ClickCapture` dejan de activar el diagnóstico de basureros.
  `-Diagnostics` añade `--runtime-diagnostics` para recuperar el detalle de
  articulaciones, carga por fases y peatones. Errores y avisos de recursos
  ausentes siguen visibles. Las alertas de FPS bajos se resumen cada 15 s;
  en diagnóstico, cada 5 s.
- La vista previa prepara mapa e imágenes en un hilo antes de montar la
  ciudad. La pantalla muestra la etapa y el tiempo transcurrido durante esa
  preparación. La creación de nodos/recursos de render sigue en el hilo
  principal; no se presenta como una carga enteramente asíncrona.
- Nueva caché descartable de imágenes procedurales, sin editar el generador
  original. Clave por fuente, versión de motor, material y tipo de mapa;
  checksum y validación de datos. Una caché incompleta se regenera. No guarda
  escenas de juego, progreso ni texturas reducidas.
- La simulación exterior se suspende en el hospital y en el interior de la
  misión de pintura. Continúa en la azotea y durante los viajes; los objetivos,
  la atención y el reloj de la misión siguen ejecutándose.
- `user://mission_preview_loading.json` registra tiempos de preparación,
  mundo, carga total y aciertos de imágenes. El terminal imprime el resumen
  `MyCity PREVIEW CARGA` antes de confirmar la misión lista.

## Evidencia

Prueba aislada de siete albedos: generación original 287.683 ms, generación
con escritura inicial 336.918 ms, lectura caliente 13.533 ms. Se compararon
bytes con el generador, normal/roughness, corrupción y bypass de caché.
Son tiempos de esa etapa, no del arranque completo ni una promesa de FPS.

Integración GL: PASS, siete aciertos en la segunda preparación (28 ms en
esa ejecución). Arranque medido 22.316 s, de los que 14.947 s corresponden a
la creación del mundo. Se hizo mientras otra partida estaba abierta; no es
un benchmark comparable con sesiones anteriores. El montaje de la ciudad
sigue siendo el principal trabajo pendiente de optimización.

Pruebas sin errores: `loading-image-cache-test.log`,
`loading-carlos_interior_pause_test.log`, `loading-carlos_rooftop_test.log`,
`loading-human_proxy_visibility_test.log`,
`loading-pedestrian_build_slicing_test.log` y `loading-integration.log`.

## Uso

Para continuar sin reiniciar la misión:

```powershell
& C:\mycity\tools\start_mission_preview.ps1 -Controls -ClickCapture
```

Añadir `-Diagnostics` cuando se necesite el detalle técnico. Los cambios
se cargan al reabrir. `-Restart` conserva su significado: respalda la prueba
y comienza otra vez desde cero; no es necesario para estas mejoras.
