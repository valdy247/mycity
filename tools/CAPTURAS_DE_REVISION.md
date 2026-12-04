# Marcar problemas mientras se juega

En la partida de revisión, apunta al lugar y haz un clic izquierdo breve
(hasta 350 ms). Se retienen la imagen visible y el contexto de ese momento:
escena, objetivo, fase, posición del jugador/cámara y métricas. Se abre un
formulario y la partida se pausa mientras escribes.

Puedes escribir qué debemos mejorar, adjuntar una imagen de referencia o ambas
cosas. Se aceptan PNG, JPG y WebP de hasta 20 MiB; el archivo original se copia
al reporte sin cargarlo como textura del juego. El formulario ofrece
**Guardar reporte** y **Cancelar**. Ctrl+Enter guarda y Escape cancela.
Cancelar el selector de archivos conserva el borrador del reporte.

Mantener pulsado para barrer no abre el formulario. Los clics normales de menús
tampoco lo abren. Tras guardar o cancelar se restablecen la pausa y el cursor
anteriores. Una nueva captura se permite un segundo después de cerrar.

```powershell
# Continuar la adaptación guardada y activar capturas por clic.
.\tools\start_airport_review.ps1 -Playthrough -Resume -ClickCapture
```

Reabrir la partida es necesario para cargar el manejador nuevo. No ejecutar
dos instancias sobre el mismo perfil. Esta opción solo existe en el arranque
QA, que rechaza los directorios de guardado principales.

La captura, el JSON con descripción y la referencia opcional quedan en:
`%APPDATA%\MyCityReview\AirportPlaythrough\review_reports`.
El JSON se publica después de guardar correctamente el PNG y la referencia.
Si hay un error de escritura, el formulario conserva texto, foto y captura
para reintentar. No se eliminan reportes ni se sobrescriben respuestas del
controlador de pruebas.

```powershell
# Reportes pendientes de revisar, con rutas a imagen y contexto.
.\tools\read_review_reports.ps1
# Marcar un reporte como revisado; conserva sus archivos.
.\tools\read_review_reports.ps1 -Acknowledge report_ID
# Consultar también los que ya se revisaron.
.\tools\read_review_reports.ps1 -All
```

El clic genera un reporte local, no un mensaje automático en ChatGPT.
Durante una sesión activa el asistente puede consultar esta cola y abrir las
imágenes. Si la sesión termina, los reportes se conservan para retomarlos.

Validado: foco de escritura, W/E no llegan al juego mientras se escribe,
pausa anterior conservada, guardar/cancelar, comentario UTF-8, foto opcional
copiada sin modificar el original, imagen/contexto congelados al pulsar,
rechazo de pulsación larga y entradas sintéticas, límite de frecuencia y
reintento tras fallo de escritura. Prueba: `review-report-editor-test.log`.
Integración de entrada: el observador recibe el clic antes de escenas que lo
consumen y recupera ese orden tras cambiar de escena; las entradas del agente
siguen llegando al juego y no crean reportes. Prueba:
`review-capture-input-order-test.log`.
Lector comprobado con el PNG/JSON real de la prueba: reconocer un reporte como
revisado lo retira de pendientes y conserva ambos archivos.

Los reportes antiguos sin descripción siguen siendo legibles. La versión de
capturas con formulario requiere reabrir la partida desde su checkpoint.
