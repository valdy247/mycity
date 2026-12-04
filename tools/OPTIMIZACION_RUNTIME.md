# Optimización de costes de ejecución

Validación terminada el 1 de diciembre de 2026. Se integran las cinco mejoras
descritas y un ahorro adicional en el cálculo de cruces. El control final
del juego completo reduce tiempo medio y p95 en exterior e interior. Persisten
tirones exteriores puntuales; el peor fotograma exterior no mejoró.

Entorno de las mediciones citadas: Godot 4.7.2, GL Compatibility, Intel UHD.
Las pruebas de render se ejecutaron secuencialmente en procesos Hidden y en
perfiles QA aislados; no en la partida `AirportPlaythrough` del usuario.

## Alcance de las cinco mejoras

### 1. Agrupar guardados periódicos

En [business_ledger.gd](../game/business_ledger.gd), `request_autosave()` marca
trabajo pendiente sin serializar ni escribir. La ventana de quietud es de
0,10 s y el límite de aplazamiento de 0,25 s; un fallo de escritura conserva
la solicitud y reintenta después de 1 s. `Main._process()` avanza este reloj
antes del retorno anticipado de una historia activa.

Los guardados periódicos de `city_life.gd` y del recorrido diario de Albertico
usan esa cola. Compras, pagos, inventario, cambios de etapa y checkpoints
siguen llamando a `save_game()` inmediatamente. El cierre de ventana también
persiste el estado pendiente. Se conservan la escritura temporal, la copia
de seguridad y la recuperación de archivos válidos.

Pruebas: [ledger_autosave_test.gd](../game/tests/ledger_autosave_test.gd) comprueba
agrupación, límite temporal, transacciones reales, recuperación y reintento;
[main_autosave_integration_test.gd](../game/tests/main_autosave_integration_test.gd)
ejercita el `_process` real de Main, historia activa, pausa, cierre y
persistencia deshabilitada. Registros: `ledger-autosave-test.log` y
`main_autosave_integration_test.log`, en `C:\mycity`.

Límite: el plazo es tiempo procesado por el juego. Una pausa no hace avanzar
el temporizador. No se trata de guardado en otro hilo ni de eliminar el coste
de una escritura inmediata.

### 2. Coordinar las actualizaciones del HUD

[business_mission.gd](../game/business_mission.gd) centraliza las solicitudes
de Main y del negocio en `refresh_hud_if_due()`, con una ventana de 180 ms.
Dinero, caja transportada, mensajes sin leer, controles desplegados y
refrescos explícitos pueden actualizarse inmediatamente. El texto solo se
asigna si cambió. En Main, los controles colapsados siguen la ruta compacta
sin construir también el panel de ayuda expandido.

Los avisos conservan su aparición y expiración independientes de esa
limitación. [hud_refresh_test.gd](../game/tests/hud_refresh_test.gd) comprueba
solicitudes duplicadas y cambios inmediatos;
[main_autosave_integration_test.gd](../game/tests/main_autosave_integration_test.gd)
añade los widgets reales de aviso, su ocultación ante un modal y su
expiración desde el tick del negocio. Registros: `hud-refresh-test.log` y
`runtime-check-main_autosave_integration_test.log`.

Límite: la firma rápida no enumera todo el estado del juego; los restantes
cambios se recogen en el refresco periódico o en llamadas explícitas. Las
pruebas funcionales y los contadores de llamadas no equivalen a una mejora
medida de FPS por sí solos.

### 3. Presupuesto de sombras del interior

[home_garage.gd](../game/home_garage.gd), `update_home_lighting()`, mantiene
luces, energías, ventanas, cortinas e interruptores. Q0 permite hasta dos
fuentes con sombras; Q1, cuatro; Q2 conserva todas las fuentes elegibles.
La selección prioriza la habitación observada y sus ventanas. Una firma,
la posición cuantizada y el solapamiento de umbrales evitan cambiar la
selección por cada pequeño movimiento.

Resultados del fixture de la vivienda real, en la sala a 1000 × 562:

| Escenario Q0 | Sombras antes | Sombras después | Draw calls antes | Draw calls después |
| --- | ---: | ---: | ---: | ---: |
| Día | 8 | 2 | 1063 | 540 |
| Noche | 5 | 2 | 527 | 332 |

Los números proceden de `home-lighting-before.log`,
`home-lighting-after.log`, `home-lighting-night-before.log` y
`home-lighting-night-after.log`. La comparación de PNG en las vistas Q2
verificadas fue idéntica; no implica identidad de todas las vistas posibles.

[home_lighting_policy_test.gd](../game/tests/home_lighting_policy_test.gd)
comprueba presupuestos, energías, interruptores, cortinas, habitación,
transiciones de puerta, noche y salida de la vivienda.
[home_lighting_benchmark.gd](../game/tests/home_lighting_benchmark.gd) utiliza
la geometría real, separada de las misiones y la economía. Esta reducción
de sombras y draw calls es una medición de ese interior, no del mapa entero.

### 4. Proxies ocultos y reutilización de avatares

[street_person.gd](../game/street_person.gd) conserva los nodos y pivotes que
dirigen el movimiento. Cuando el visual real suprime el proxy, omite el
parpadeo de sus ojos ocultos. [daniel_humanoid.gd](../game/daniel_humanoid.gd)
actualiza la visibilidad al cambiar de estado, sin recorrer las mallas del
proxy en cada frame. Los modos clásico/estático y el fallback restauran el
estado correspondiente. El escritor separado de caras del aeropuerto tiene
su propia guarda, comprobada por la prueba de visibilidad de proxies.

[city_human_visual.gd](../game/city_human_visual.gd) puede retener hasta
cuatro adapters ambientales ya inicializados, además del límite existente
de 18 visuales ambientales activos. No reutiliza actores de historia,
prioritarios, del aeropuerto explícito o con papel de incidente. Exige el
mismo `source_path` y la misma rama de escena.

Los retenidos están ocultos, desactivados y fuera del grupo global de
visuales. Se eliminan las referencias al actor anterior y sus pivotes,
actividad y objetos; se restauran posición, rotación y escala de todos los
huesos calibrados y los valores de blendshapes. El pool pertenece a la
escena y desaparece con ella. La identidad, posición, fase y objetos
transportados siguen perteneciendo a `Person`.

El control QA `--no-human-pool`, después de `--`, desactiva únicamente
guardar/recuperar instancias del pool. Mantiene proxies, modelos y límites;
permite comparar el mismo candidato con y sin reutilización.

Pruebas y límites de las medidas:

- [human_proxy_visibility_test.gd](../game/tests/human_proxy_visibility_test.gd):
  ojos, pivotes, modos y fallback.
- [airport_proxy_faces_test.gd](../game/tests/airport_proxy_faces_test.gd):
  guarda del escritor de caras proxy del aeropuerto.
- [human_visual_pool_test.gd](../game/tests/human_visual_pool_test.gd): ID de
  instancia reutilizado, modelo exacto, separación entre ramas, referencias
  nuevas, restauración de huesos/cara, exclusiones, límites y destrucción de
  escena. Ejecutar mediante
  [run_human_visual_pool_test.ps1](../game/tests/run_human_visual_pool_test.ps1),
  que inspecciona el registro completo y rechaza errores del motor aunque el
  script haya impreso `PASS` y salido con código 0.
- [albertico_table_hands_test.gd](../game/tests/albertico_table_hands_test.gd):
  121 poses con rig real, contacto, ausencia de cruce y recuperación al
  soltar/sentarse. En GL se conservaron los resultados: error máximo de
  muñeca de aproximadamente 4,45 mm.

`human-visual-pool-clean-render.log` registra, en un escenario pequeño con
`airport_worker.glb`, primera preparación en el proceso de 1604,857 ms,
instancia nueva caliente lista en una media de 81,7692 ms y rebind síncrono
de 344 µs. **Son relojes distintos:** el tiempo hasta estar listo incluye
los frames de registro/calibración; el rebind mide CPU síncrona. No dividir
esos valores para anunciar una mejora de FPS. Se deshabilitó la caché
persistente en ese fixture, pero los recursos y límites ya preparados se
reutilizaron en memoria para las muestras calientes. No es una medición
de disco físicamente frío.

En el mismo fixture, el delta de memoria estática al alcanzar cuatro
retenidos fue de 742 612 bytes. Es el delta del escenario, no una medida de
VRAM ni del coste total de personajes del juego. La primera preparación de
un modelo nuevo sigue pudiendo bloquear; el pool no la elimina. El beneficio
del pool sobre la cola de frames del juego completo permanece sin validar.

### 5. Repartir las actualizaciones de peatones

[monte_pedestrians.gd](../game/monte_pedestrians.gd) conserva el intervalo de
65 ms y distribuye vencimientos por fase determinista de `style_id`, sin
consumir el RNG de rutas. Cada actor recibe el tiempo real acumulado desde
su actualización anterior. Los objetivos de cesión de paso y replanteos de
incidentes mantienen la compuerta común; un delta grande se consume una
vez, sin ráfaga de movimientos de recuperación. Las transferencias limpian
los relojes pertinentes.

[pedestrian_update_schedule_test.gd](../game/tests/pedestrian_update_schedule_test.gd)
comprueba conservación de tiempo, cadencia aproximada por persona, urgencia,
delta largo y RNG a 30/60/120 Hz. Con 32 agentes sintéticos, el registro
`pedestrian-update-schedule-test.log` muestra picos de 18/10/6 actualizaciones
por tick, respectivamente. Esa distribución no certifica la cola de frames
del juego completo. El orden de encuentros y planificación puede cambiar
al escalonar agentes, aunque el scheduler no consuma números aleatorios.

Se mantiene el índice local de destinos previamente incorporado. Su
cobertura funcional está en
[pedestrian_destination_query_test.gd](../game/tests/pedestrian_destination_query_test.gd),
[pedestrian_destination_test.gd](../game/tests/pedestrian_destination_test.gd)
y [pedestrian_build_slicing_test.gd](../game/tests/pedestrian_build_slicing_test.gd).
La optimización anterior de tráfico y búsquedas de peatones se documenta
separadamente en [OPTIMIZACION_TRAFICO_PEATONES.md](OPTIMIZACION_TRAFICO_PEATONES.md).

## Ahorro adicional en cruces

[traffic_bypass.gd](../game/traffic_bypass.gd) conserva los mismos puntos,
operaciones de coma flotante, horizonte de 48 m, máscaras y consultas físicas.
`_junction_samples()` recorre la ruta según la necesita, sin copiar primero
hasta 80 entradas de ruta y 45 de continuación que a menudo no utilizará.
La selección termina cuando encuentra una distancia de parada cero: las
distancias posteriores no pueden mejorarla y se conserva el primer empate.
También reutiliza una distancia origen-centro que antes calculaba varias veces.

[junction_sampling_equivalence_test.gd](../game/tests/junction_sampling_equivalence_test.gd)
compara contra la versión anterior congelada: **1166 casos con salidas
exactamente iguales**, entradas intactas y sin consumir RNG, más tres casos
del gate real que comprueban prioridad y reservas. Incluye rutas cortas,
wrap, continuación, duplicados, vacíos y límites de muestreo. El registro
`junction-sampling-equivalence-final.log` terminó con código 0 y cero errores
del motor. También pasan `runtime-final-traffic_sensor_test.log` y
`runtime-final-traffic_signals_test.log`.

En seis tandas alternadas de 384 llamadas, sobre 32 rutas largas deterministas,
la mediana síncrona bajó de **60,925 a 40,201 ms** por tanda. El checksum fue
idéntico. Hubo variación entre tandas; este dato mide la función y su entorno
de ejecución, no equivale a una mejora de FPS del mismo porcentaje.

## Medición del juego completo

La prueba de componentes anterior no sustituye a la integración con Main,
HUD, economía, personajes y vivienda reales. El fixture
[runtime_game_benchmark.gd](../game/tests/runtime_game_benchmark.gd) compara
copias `runtime-baseline` y `runtime-candidate` con el mismo checkpoint QA,
semilla 812811, física a 60 Hz, ventana de 1000 × 562, controles inactivos y
procesos secuenciales. Prepara primero la red estática y separa calentamiento
de las muestras. Los controles citados tienen 20 s de muestra por vista.
La partida original del usuario queda fuera de ese perfil.

Los controles exploratorios previos al ajuste de cruces se conservan como
evidencia de la investigación, no como la comparación final:

| Control exterior | p95 de frame | Frames > 50 ms | Archivo JSON en `C:\mycity` |
| --- | ---: | ---: | --- |
| Baseline repetida A2 | 22,232 ms | 0 | `runtime-game-baseline-control.json` |
| Candidato completo B | 31,459 ms | 24 | `runtime-game-candidate-clean.json` |
| B sin pool | 27,960 ms | 21 | `runtime-game-candidate-no-pool.json` |
| Control sin escalonado | 33,575 ms | 21 | `runtime-game-candidate-no-stagger.json` |
| SAFE, peatones/personajes anteriores | 23,512 ms | 19 | `runtime-game-candidate-safe.json` |

Estos controles no permiten atribuir todos los picos al pool o al
escalonado: SAFE también conserva picos. Los tiempos medios y los p95
individuales de callbacks no describen por sí solos la cola de un frame.
La simulación evoluciona y no garantiza imágenes o trayectorias idénticas
entre variantes.

La instrumentación temporal encontró acumulación de cinco a ocho ticks de
física dentro de un fotograma. En un evento de 114,464 ms, el intervalo tras
el dibujo ocupó 91,660 ms y Main ejecutó 84,292 ms de física en seis ticks.
El diagnóstico equivalente del código anterior también reprodujo el problema:
el tráfico concentró aproximadamente el 59 % del tiempo acumulado de Main.
Los temporizadores globales no se interpretaron como CPU de scripts ni los
spans de render como tiempo de GPU. Los callbacks instrumentados añadían
trabajo: todas esas envolturas se retiraron antes del control final.

### Control final sin instrumentación temporal

Archivos: [runtime-game-final-baseline.json](../runtime-game-final-baseline.json)
y [runtime-game-final-candidate.json](../runtime-game-final-candidate.json).
Se ejecutó primero baseline y después candidato, restaurando exactamente el
mismo archivo inicial de partida entre ambos. No se ejecutaron otros tests
durante las muestras. Los registros completos terminaron con cero errores.

| Vista y métrica | Antes | Después |
| --- | ---: | ---: |
| Exterior: media por fotograma | 17,731 ms | 14,347 ms (-19,1 %) |
| Exterior: p95 por fotograma | 53,964 ms | 38,364 ms (-28,9 %) |
| Exterior: fotogramas > 50 ms por muestra | 70 | 54 |
| Exterior: máximo por fotograma | 153,171 ms | 161,168 ms |
| Exterior: media de Main por tick de física | 8,856 ms | 8,047 ms (-9,1 %) |
| Interior: media por fotograma | 8,936 ms | 6,528 ms (-26,9 %) |
| Interior: p95 por fotograma | 18,168 ms | 13,433 ms (-26,1 %) |
| Interior: máximo por fotograma | 55,317 ms | 43,636 ms |
| Interior: draw calls | 1014 | 511 |
| Interior: primitivas | 48 974 | 48 974 |

En las muestras exteriores se conservan 25 vehículos de servicios,
30 peatones normales más cinco locales, 20 humanoides activos,
23 679 nodos de navegación y la misión completada. Al comenzar la muestra
interior hay 31 peatones en baseline y 30 en el candidato; al terminar,
ambos tienen 30. No se redujo la física de 60 Hz ni se limitaron sus
pasos para ocultar el coste. La fachada de la casa y sus vecinos no cambia.
Las capturas exteriores y del interior se revisaron visualmente.

El escalonado cambia el orden de encuentros: el candidato termina con
3080 CUP adicionales y una botella de aceite y cuatro huevos menos que
baseline. La diferencia coincide con ventas a precios existentes
(2600 + 4 × 120); la misión sigue en `done` y no se repite su recompensa.
La geometría exterior visible puede variar por los ciudadanos que entran
en escena: estas muestras comparan carga y densidad equivalentes, sin
prometer trayectorias o píxeles idénticos de cada peatón.

Se mantienen pool y escalonado junto con guardados, HUD, proxies y sombras:
las comprobaciones funcionales pasan y el conjunto final mejora media y p95.
La comparación no asigna un porcentaje de FPS independiente a cada cambio.
El pool añade una pequeña reserva de memoria y no elimina la primera carga
de un modelo nuevo. **Los tirones exteriores no están resueltos por completo**:
el máximo no mejoró y aún hubo 54 fotogramas de más de 50 ms en esa muestra.
Son mediciones de 20 s, con render sin VSync a 1000 × 562 en esta laptop;
no garantizan los mismos resultados en movimiento, otras zonas o equipos.

## Validación y conservación de evidencia

Los registros principales están en `C:\mycity`; las pruebas, en
`game/tests`. Los perfiles QA tienen sus propias guardas y archivos de
prueba. Las capturas y mediciones de rigs requieren GL real: headless
produjo una calibración de piel distinta y no valida el alcance físico de
las manos. Las pruebas pequeñas de lógica pueden ejecutarse headless.

Revisar siempre el registro completo. El fixture de autosave provoca
deliberadamente un fallo de E/S para comprobar el reintento; ese caso
negativo debe identificarse, no confundirse con un error inesperado del
motor. En las pruebas de pool y render no se acepta un error nativo solo
porque después aparezca `PASS`.

La validación funcional incluye guardados, cierre/pausa, HUD, aeropuerto,
interacción doméstica y etapas de Albertico, además de los fixtures de
tráfico, peatones, luces y rigs indicados arriba. El fixture antiguo de
economía carecía del campo obligatorio `minutes`: se verificó el mismo fallo
en baseline y se corrigió solo el fixture, añadiendo también el caso de
cafetería cerrada. El registro válido es `runtime-economy-valid-fixture.log`.

Se comprobaron nuevamente los 32 hashes de las partidas originales:
**32 sin cambios**. También permanece idéntico el checkpoint jugado de
`AirportPlaythrough`. Los cambios están en código local; las pruebas de
guardado y simulación económica usaron los perfiles QA aislados
`RuntimePerformance` y `AirportCapture`.

Se sincronizaron los 74 scripts raíz finales con la copia cerrada
`C:\mycity-review\airport-playthrough`, con cero diferencias de hash.
Su código anterior quedó respaldado en
`C:\mycity-backups\runtime-final-playthrough-before`; no se abrió el juego
ni se cambió su checkpoint durante esa sincronización.
