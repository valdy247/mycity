# Revisión jugada del capítulo 1

Sesión del 30 de noviembre de 2026. En curso; no certifica todavía el final
de la misión de Albertico.

## Cómo se juega y se protege el progreso

Proyecto de prueba: `C:\mycity-review\airport-playthrough`.
Datos: `%APPDATA%\MyCityReview\AirportPlaythrough`.
Una sola instancia gráfica, ventana de 1000 × 650 arriba a la izquierda.
El controlador QA inyecta eventos normales de teclado y ratón; no modifica
posición, inventario ni etapas. Las capturas salen del viewport real.
`tools/review_player_input.ps1` conserva comandos y respuestas en
`review_trace.jsonl` dentro del perfil de prueba.

```powershell
# Inicio nuevo (reinicia SOLO el punto del aeropuerto de este perfil).
.\tools\start_airport_review.ps1 -Playthrough -Controls
# Reabrir el mismo checkpoint del aeropuerto, sin reiniciarlo.
.\tools\start_airport_review.ps1 -Playthrough -Controls -ContinueAirport
# Continuar la adaptación ya guardada en La Habana.
.\tools\start_airport_review.ps1 -Playthrough -Controls -Resume
```

No ejecutar dos instancias sobre este mismo perfil.

## Recorrido comprobado hasta ahora

- Migración desde el inicio: acercarse, escuchar, entregar pasaporte, esperar
  toda la conversación, recoger documento y cruzar el pasador.
- Recoger el carrito, moverlo, estacionarlo, recoger ambas maletas de la
  cinta, cargarlas por separado y atravesar la salida.
- Estacionar junto al taxi, escuchar al chofer, cargar ambas maletas y esperar
  el cierre del maletero. Alcanzado el paso 16/17 mediante entradas normales.
- Copia del checkpoint con equipaje cargado:
  `C:\mycity-backups\playthrough-20261130\airport-complete-luggage`.
- Viaje: siete frases completas, título y cambio normal a la ciudad. Menú
  durante COMPLETE comprobado gráficamente y reanudado sin reinicio.
- Llegada a vivienda: sacar y llevar las dos maletas por separado, entrar
  apuntando a la puerta y dejarlas sobre sus marcas. Estado 2/2 confirmado.
- Secuencia de billetera/pago: cuatro frases completas y salida del taxista
  por el tráfico normal. Se desbloqueó `morning.bed`, sin omitir acciones.

## Fallos encontrados y correcciones

1. **Carrito bloqueado al recogerlo mirando a la cinta.** Reproducido en la
   partida: jugador `(-0.1759, 0.87084, -13.3303)`, orientación PI, carrito
   `(-0.9776, 0.03, -14.237)`. Aceptaba la recogida y luego anulaba cualquier
   desplazamiento porque todas las posiciones delanteras chocaban con la
   cinta. La recogida ahora comprueba una posición libre antes de cambiar
   propiedad/guardado; si no existe, pide girarse. El fallo de guardado también
   restaura la transformación física. Prueba con física real y las mismas
   coordenadas: PASS (`airport-cart-attach-test.log`).
2. **Escape bloqueado durante el viaje del aeropuerto.** La etapa COMPLETE
   rechazaba el menú. Se permite abrirlo y se conservan las pausas de movimiento,
   audio, diálogo y transición. Prueba de las 18 etapas: PASS
   (`airport-menu-test.log`). Comprobación gráfica PASS: 6,3 segundos con taxi
   y frase inmóviles, cursor libre, seguida de reanudación con Escape. Capturas
   `97a226a3f293672a.png` y `5256d52701fa9d4d.png` en `review_captures`.
3. **Controles de ventana interceptados durante la adaptación.** Escape,
   F10/F11 y recaptura del ratón se atienden antes de consumir entrada narrativa.
   La cámara no gira con el cursor liberado. Regresión gráfica y headless:
   PASS (`story_window_input_test.gd`).
4. **Objetos domésticos en la mano bloqueaban otras interacciones.** G ahora
   devuelve exclusivamente objetos propiedad del sistema doméstico a su lugar
   conservando contenido e inventario; X conserva el retorno de herramientas.
   La ruta se atiende antes de la entrada narrativa. Se protegen maletas,
   cajas, mesa de misión y la escoba durante la limpieza obligatoria. Regresión
   PASS (`home-return-test.log`); comprobación jugada en vivienda pendiente.
5. **El jugador y el chofer podían atravesarse.** Cápsula pequeña del chofer
   mientras está a pie y comprobación barrida de su siguiente paso. Si el
   jugador ocupa el recorrido, el chofer pide espacio; retoma al apartarse.
   La cápsula se desactiva antes de sentarse en el taxi. Prueba de colisión,
   bloqueo y recuperación de ambas rutas: PASS (`airport-driver-space-test.log`).
6. **Flecha de la cama demasiado grande al acercarse.** El marcador de la
   rutina matinal se oculta cuando ya se puede usar cama, lavabo o puerta,
   conservando el texto de interacción. Comprobación gráfica PASS en
   `8120f04dd62b15bd.png`: cama visible y texto de interacción sin flecha encima.
7. **Cola de preparación peatonal sin cesiones.** Se reparte el trabajo de
   comercios, paradas y clasificación entre fotogramas, conservando orden,
   topología y callbacks. Se añaden tiempos por fase, incluidos el máximo bloque
   entre esperas y la población inicial. Regresiones de destinos y construcción:
   PASS. Todavía no se atribuye el parón completo de 15 s a una fase concreta.

8. **Albertico cruzaba los brazos al cargar la mesa.** Reporte real
   `report_1796088916892_20256_2494492_1`, descripción «sus manos se cruzan».
   Los dos agarres se asignaban desde el eje del tablero y quedaban invertidos
   respecto al cuerpo en uno de sus extremos. Ahora se emparejan en el espacio
   del actor. La mesa baja también quedaba fuera del alcance de sus brazos:
   se inclina el torso solo al cargarla, sin cambiar altura ni dimensiones del
   tablero. Al soltarla, cargar otro objeto o sentarse recupera su postura.
   Regresión con el avatar y renderizador GL reales: 121 poses, ambos extremos,
   varios giros y fases de marcha, PASS; error máximo de muñeca 4,45 mm.
   La misma prueba sobre el código anterior falla por cruces y alcance.
   Evidencia: `albertico-table-hands-before.log`,
   `albertico-table-hands-fixed.log` y `tests/albertico_table_hands_test.gd`.
   Verificación realizada en AirportCapture; se requiere reabrir la partida
   para cargar el código. No se reinició la sesión del usuario.

La figura negra junto a la primera maleta se investigó: es la mochila doméstica
de `backpack.gd`, no una segunda maleta entregada ni una duplicación de propiedad.

Rutina matinal jugada: dormir, cepillarse y lavarse completados; puerta del baño
transitable. Primera visita de Albertico iniciada con avatar dedicado y diálogo
completo en curso. Detalle visual menor registrado: el lavado muestra manos/agua
recogida y cierre de ojos, pero no se aprecia un chorro saliendo del grifo.

Reanudación gráfica desde el paso 16 guardado, con estas correcciones:
`chapter1-playthrough-fixed.log`. No se sembró otro checkpoint.
Viaje automático completó sus siete frases y la transición normal a La Habana;
no se omitieron diálogos ni se avanzó manualmente la misión.

## Rendimiento

Las muestras son del equipo Intel UHD, de esta ventana y de una sola instancia;
no son un objetivo garantizado. En el aeropuerto se observaron aproximadamente
60–150 FPS durante migración/equipaje y más al mirar al exterior. La primera
preparación del perfil nuevo tardó 29,8 s. No equivale a una medición de la ciudad.

El prólogo de la ciudad ahora registra por separado los tiempos de ciudad,
guaguas, taxis, tráfico, peatones, tráfico doméstico e historia. Antes este ramal
no alimentaba los máximos de rendimiento, por lo que `max ms={}` no permitía
atribuir las caídas de FPS a un sistema concreto.

Llegada exterior: 44–60 FPS con 762–779 llamadas. Durante la preparación de la
red peatonal se observaron parones y una caída puntual a 13 FPS; el registro
identificó hasta 38,178 ms en tráfico. Otra muestra tuvo 82,816 ms en peatones.
La construcción completa registró 79,7 s de tiempo transcurrido distribuido;
esa cifra no significa un único bloqueo de 79,7 s. Se está revisando la cola
de construcción que todavía no cedía entre comercios y paradas.

Tras la corrección, conexión del grafo: 53,65 s transcurridos, 4,30 s de trabajo
repartidos en 3.206 cesiones, bloque máximo registrado 3,823 ms. La cola final
registró máximos de 0,454 ms en comercios, 1,549 ms en paradas y 1,209 ms en
clasificación. Son tiempos de pared por bloque, afectados por la planificación
del sistema; no son un límite rígido ni una medición de CPU exclusiva.

Actualización de tráfico y peatones: se confirmó el coste de comparar las
25.161 puertas en cada lote de basureros. Se sustituyó por invalidación
versionada y preparación distribuida; las búsquedas de destinos peatonales
usan ahora un índice espacial que conserva las decisiones originales.
En la prueba de componentes con mapa real, tráfico p95 frente a casa:
21,529 → 5,176 ms; peatones: 4,834 → 3,106 ms. Población y cantidades de actores
que se desplazaron coincidieron. Once regresiones PASS y guardados intactos.
El protocolo, límites y resultados están en
[OPTIMIZACION_TRAFICO_PEATONES.md](OPTIMIZACION_TRAFICO_PEATONES.md).
Estas cifras no representan una nueva partida completa de aeropuerto a cierre.
