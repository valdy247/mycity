# Aeropuerto: primera pasada de revisión

30 de noviembre de 2026. Cambios locales, sin commits ni push.

## Partida protegida

La herramienta `start_airport_review.ps1` prepara un proyecto de revisión en
`C:\mycity-review\airport` con datos separados en
`%APPDATA%\MyCityReview\Airport`. Los recursos grandes se enlazan para evitar
duplicar todos los modelos y audios. Los scripts/configuración se copian al
lanzar; cambiar el código no cambia la instancia que ya está ejecutándose.

El arranque de QA rechaza explícitamente la carpeta de guardados principal.
Se respaldaron los datos antes de empezar. La comprobación SHA256 encontró
**32 archivos originales sin cambios**. El progreso de las ventanas de revisión
pertenece al perfil de prueba, no se fusiona con la partida real.

```powershell
# Inicio desde el aeropuerto, en el perfil de prueba.
.\tools\start_airport_review.ps1
```

El lanzador reinicia el punto inicial del aeropuerto **solo en ese perfil**.
No volver a lanzarlo para continuar una sesión de prueba abierta. Para medir
sin sustituir ese perfil se admite `-Measurement`, que usa otra carpeta de datos.

## Cambios aplicados

- Caché persistente de personajes preparados. Conserva mallas, esqueleto,
  materiales y mapa de huesos; evita repetir importación GLB y reducción de
  texturas en cada arranque. Se invalida por contenido del modelo, versión de
  Godot, límite de textura y versión del formato. Corrupción o escena inválida
  provocan regeneración desde el original.
- La primera preparación sigue teniendo coste. La caché utiliza espacio local
  en disco; los ocho modelos preparados observados sumaron aproximadamente
  206 MB. Es caché regenerable y no contiene los guardados de misiones.
- Arquitectura estática: **529 cajas → 120 lotes MultiMesh**, agrupados por
  material y celdas espaciales. Se preservan colisiones, barreras, luces de
  estado, transparencias, maletas y los 84 listones móviles de la cinta.
- Luz de relleno suave en la ventanilla de migración, sin mapa de sombras,
  para ayudar a leer el rostro bajo el techo de la cabina.

## Verificación y límites

- El perfil protegido fue validado por rechazo en la carpeta principal.
- Caché: pruebas de esqueleto, piel, materiales/texturas, invalidación,
  reescritura y recuperación ante corrupción: PASS.
- Lotes: materiales, exclusiones, colisiones, repetición y transformaciones
  completas bajo rotación/escala del padre: PASS; estas últimas se comprobaron
  con OpenGL real en Intel UHD, no con el renderer dummy.
- Flujo de equipaje: ambos órdenes de maletas, carrito estacionado o movido y
  carga obligatoria antes de salir: PASS.
- Observación de la revisión manual: migración superada y paso 14/17, carga de
  la segunda maleta en el taxi. Esto no equivale a una prueba completa hasta
  Albertico.
- Primera preparación registrada: 24,9 s; siguiente arranque con siete HIT de
  caché: 6,6 s, ambos con 18/18 humanos listos. Son medidas de esos arranques,
  no una garantía. Otra revisión con dos juegos abiertos tardó 15,4 s.
- No atribuir cambios de FPS a la optimización con varias instancias abiertas;
  la reducción de lotes y la reutilización de recursos sí están comprobadas.

Registros: `airport-baseline-review.log`, `airport-migration-review.log`,
`airport-batched-review.log`, `human-cache-test.log`,
`airport-static-batch-gl-test.log`, `airport-progress-regression.log`.

Los modelos de personajes aún son los existentes. La renovación del personaje
piloto y sus animaciones, el resto del taxi/llegada y el recorrido completo de
Albertico siguen pendientes. No se ha importado ningún MetaHuman ni migrado
el motor.
