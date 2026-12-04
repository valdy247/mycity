# Vistas previas de misiones

La primera entrada disponible es `blocks`: segundo trabajo de Carlos,
levantar una pared de bloques e instalar una ventana en una azotea.
La misión procede del commit `e213e1e27d3dc072134d8f60b736cacefb94ba26` y usa
sus materiales, guía, salida y pago normales. Por defecto la prueba entra
directamente en la azotea real para jugar la segunda misión.

```powershell
# Prepara/copias sin abrir una segunda ventana mientras hay otra partida activa.
& C:\mycity\tools\start_mission_preview.ps1 -Mission blocks -PrepareOnly

# Abre o reanuda la vista previa. El juego actual debe estar cerrado.
& C:\mycity\tools\start_mission_preview.ps1 -Mission blocks

# Repite desde cero en la azotea. Respalda antes el preview anterior.
& C:\mycity\tools\start_mission_preview.ps1 -Mission blocks -Restart

# Opcional: comenzar con la llamada original en vez de subir directamente.
& C:\mycity\tools\start_mission_preview.ps1 -Mission blocks -Restart -IncomingCall
```

La ventana se abre en la parte superior izquierda, a 1000 × 650. `P` abre
el teléfono y el contacto Carlos; `E` interactúa. Se conserva el dinero de
la copia de origen; el material de esta obra lo facilita la misión.

## Alcance del estado preparado

El perfil es exclusivamente `MyCityReview/MissionPreviewBlocks`. Al crear
una prueba, el launcher copia el checkpoint de `AirportPlaythrough` y las
referencias geográficas disponibles. El entrypoint prepara en esa copia:

- llegada e inversión de Albertico finalizadas;
- pintura de Carlos y tutorial de la rueda completados;
- primer capítulo de Daniel completado, sin arresto activo;
- manos libres, energía completa y las 10:00 para revisar la construcción;
- obra aceptada, cero bloques colocados y ventana sin instalar.

La entrada directa localiza un edificio real mediante las comprobaciones
físicas de la misión y espera a que su suelo esté registrado antes de jugar.
`-IncomingCall` conserva el inicio por teléfono con la espera acortada.
Los otros contactos narrativos no ofrecen nuevos
capítulos durante este preview. El estado previo se guarda en
`mission_preview_source_blocks.json`; `mission_preview_origin.json` registra
el hash de la copia de origen. Las partidas originales y `AirportPlaythrough`
no se escriben desde este proyecto.

El progreso de bloques/pago se guarda dentro del propio preview. Ejecutar
el launcher sin `-Restart` reanuda esa copia; no reinicia ni vuelve a conceder
recompensas. `-Restart` respalda el preview antes de volver a preparar los
requisitos desde el origen. El sistema queda separado para añadir otras
misiones mediante una nueva entrada explícita, con su preparación propia.

## Límites

Esta entrada no completa la obra automáticamente ni demuestra que toda su
jugabilidad haya sido validada. La llamada de la misión recuperada es el
mensaje y diálogo escritos que ya contenía; no se añadió una nueva grabación
de voz. El arranque GL se verificó: azotea activa, suelo registrado y 0/97
bloques, sin errores de ejecución. La interacción completa queda por probar.

Los flags `-Controls` y `-ClickCapture` activan las ayudas del controlador QA
para este perfil; se mantienen los controles normales de teclado.

`-Diagnostics` activa trazas técnicas detalladas de carga, humanos y basureros.
Las capturas ya no activan ese ruido por defecto. La preparación de mapa y
texturas usa un hilo y una caché de imágenes sin cambiar la calidad. Los
tiempos quedan en `user://mission_preview_loading.json`.
Detalles y límites: `tools/REVISION_CARGA.md`.
