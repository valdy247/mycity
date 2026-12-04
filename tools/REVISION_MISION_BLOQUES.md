# Revisión de los reportes de la azotea

Estado: revisión realizada; propuestas pendientes de implementación y prueba.
Fuente: tres PNG/JSON del perfil MissionPreviewBlocks, sesión 36392.

## Lo señalado y su causa

1. `report_1796112100178_36392_139447_1`: remate desalineado,
   bloques poco creíbles, falta de mezcla y pavimento impropio de una obra.
   Las paredes laterales terminan en z=-1.25; el muro nuevo está centrado
   en ese plano y tiene 0.19 m de espesor. Su cara frontal sobresale 9.5 cm.
   Hay que derivar un mismo plano de remate para bloques, guía, dintel y
   ventana. El suelo hereda baldosas porque rooftop._solid llama al helper
   home_garage._solid: cualquier piso grande de capa 2 recibe material tile.
   La corrección debe ser local a la azotea: losa de hormigón y acabado de
   obra, conservando soporte físico y sin alterar los pisos de las casas.

2. `report_1796112288802_36392_328067_2`: la persona señalada es Carlos.
   El personaje se instancia y queda quieto en (2.8,0,0.3). Solo tiene una
   función al cobrar al final. Debe participar: enseñar la primera hilada,
   preparar/pasar material y ayudar a sujetar el marco; intervenciones por
   fase, sin añadir otro NPC ni búsqueda de caminos continua.

3. `report_1796112320595_36392_359851_3`: falta de variedad y propósito.
   Hoy se repite recoger/andar/colocar para cada uno de los 97 bloques, sin
   preparación de mezcla ni decisiones de ejecución. El número de piezas
   visibles no tiene por qué convertirse en 97 viajes idénticos.
   El ciclo completo exige al menos 197 pulsaciones E entre recoger, poner,
   instalar y cobrar. Cada bloque guarda el checkpoint de forma síncrona.

## Propuesta de experiencia

- Presentación breve: explicar para quién se termina el cuarto y qué
  trabajo futuro permite conseguir. Es una propuesta narrativa, no diálogo
  ya implementado.
- Preparar una tanda de mortero con cemento, arena y agua: una acción corta
  con resultado visible; sin simulación de fluidos ni esperas largas.
- Construir por hiladas: extender mezcla y alinear; primera colocación
  guiada, luego materiales próximos/pequeñas tandas para reducir viajes.
  Mantener el control de colocación, sin exigir un minijuego por cada bloque.
- Cambiar de actividad al alcanzar el hueco: apoyo de Carlos, nivelar el
  marco, fijarlo y revisar el resultado. Cierre con pago y progreso laboral.
- Objetivo de duración inicial: 5–8 minutos, ajustado tras jugar; no es una
  duración medida de una implementación existente.

## Rendimiento y valor del trabajo

Los reportes registran 60, 49 y 42 FPS, con 141, 1057 y 1243 draw calls.
Las cámaras y el tiempo de simulación cambian: no es una comparación
controlada ni demuestra que los 14 bloques adicionales causen esa caída.
Comparar antes/después desde la misma cámara, resolución y estado de ciudad.

Usar un modelo sencillo de bloque hueco, malla/material compartidos y
agrupación de bloques colocados; evitar un cuerpo dinámico por bloque.
La mezcla puede usar estados visuales y animaciones cortas. Comprobar también
el coste de la ciudad visible desde la azotea.

Al cambiar a trabajo por hiladas, revisar la frecuencia de guardado con
checkpoints por acción significativa y salida. La interacción actual prueba
distancia y apuntado, pero no oclusión: debe impedir recoger o colocar a
través de una pared. Ambos cambios requieren validación de reanudación.

El pago final actual es 2400 CUP. Entre las capturas de 6 y 20 bloques,
el saldo aumenta de 89560 a 105080 CUP sin terminar la obra. La copia de
prueba conserva existencias del negocio y Albertico las vende. La semilla
tenía 6 pollos, 6 aceites y 79 huevos, con valor de venta de 79080 CUP;
el saldo posterior de 144000 coincide con 64920 iniciales más esas ventas.
No se debe cambiar la economía principal a partir de este preview.
Para evaluar la recompensa, ofrecer una prueba con ventas pasivas pausadas
solo en la copia; para la historia, valorar reputación/desbloqueo de trabajos
además del efectivo.

## Comprobaciones para dar la revisión por implementada

- Remates enrasados, losa sin baldosas y bloques con juntas legibles.
- Preparación de mortero y progresión por fases, con Carlos participando.
- Reanudar conserva mezcla, hilada y ventana; pago una sola vez.
- Probar obra completa y salida con material, sin alterar la partida fuente.
- Comparación de rendimiento equivalente; no prometer FPS por las capturas.

Esta revisión no modifica todavía la misión ni su progreso de prueba (20/97).
