# Laboratorio de seis personajes: esqueleto, VAT e híbrido

1 de diciembre de 2026. Laboratorio aislado y exploración de ciudad terminados:
**VAT no mejora el rendimiento de estos seis modelos en esta laptop**.
Reduce llamadas de dibujo y algo de CPU del callback de animación, pero
el tiempo total por fotograma y el p95 empeoran en los dos pares comparables.
La exploración de ciudad tampoco aportó evidencia para adoptarlo. Se conserva
el sistema de personajes del juego principal.

## Entorno y alcance

- Laptop con Intel Core i3-1125G4 e Intel UHD Graphics.
- Godot 4.7.2, OpenGL 3.3, renderizador Compatibility.
- Resolución nativa detectada y renderizada: **1920 × 1080**, escala 3D 1,0.
  El sistema informa DPI 120. No se redujo el tamaño del SubViewport.
- Proceso GL real con ventana oculta; no headless. VSync desactivado y render
  sin límite para medir margen. La pantalla informa aproximadamente 60,02 Hz.
- Cámara, luz direccional, ambiente, suelo, resolución y posiciones constantes.
  Los seis cuerpos completos están visibles, con unos 302 píxeles de altura.
- Sombras de los personajes **desactivadas en todas las variantes**, como en
  sus visuales originales. No se comparan seis personajes con IK, diálogos,
  sombras complejas o primeros planos de rostro.
- Cada muestra dura **12 s**; son ocho muestras, con calentamiento de 4 s
  por condición según la configuración del fixture. La preparación y el bake
  no forman parte de las ventanas medidas.

El activo es `res://characters/local/airport_worker.glb`: **4158 vértices,
dos superficies y 80 huesos**. Se reutiliza el mismo modelo, materiales y
texturas para los seis. Es un caso favorable para agrupar con MultiMesh:
seis modelos diferentes o muchos materiales pueden necesitar más grupos.

El GLB no incluye clips de AnimationPlayer. Se hornearon dos ciclos de 2 s
a 30 muestras/s, caminar e idle, generados a partir de `StreetPerson.animate`
y `DanielHumanoid._sample_pose`. En el laboratorio caminan en el sitio y
con desfases deterministas. **VAT no añadió movimientos más naturales**:
reproduce una versión precalculada de los movimientos que ya teníamos.

## Qué se compara

1. `empty_fresh`: fondo antes de crear modelos o recursos VAT.
2. `static_baked_mesh`: seis mallas de una pose fija, sin Skeleton activo.
3. `rig_current_original_material`: material original y actualización del
   adaptador actual, con su LOD de animación. Sirve de referencia de producción;
   no es el mismo controlador temporal del par canónico A/B.
4. `rig_control_A`: seis rigs con cuerpo periódico controlado a 30 Hz y PBR común.
5. `vat_B`: seis reproducciones VAT de los mismos ciclos y PBR común.
6. `hybrid_2rig_4vat`: dos rigs y cuatro VAT, con PBR común.
7. `vat_B_reverse`.
8. `rig_control_A_reverse`.

Hay un par A/B y otro B/A: patrón ABBA con la condición híbrida intercalada.
No son cuatro procesos independientes ni una caracterización estadística de
todas las condiciones térmicas de la laptop. El escenario del laboratorio
no tiene la simulación urbana que evoluciona entre casos de ciudad.

El control A y VAT comparten un shader PBR de laboratorio, conservando albedo,
mapa normal, UV, roughness, metallic, specular y colores de vértice. El material
original se conserva como referencia separada para revelar diferencias de
traducción de material. Esta implementación controlada admite el PBR opaco
de ese modelo; no convierte arbitrariamente todos los materiales de Godot.

## Resultados de fotogramas

Fuente conservada: [vat-lab-benchmark.json](../vat-lab-benchmark.json).
Los tiempos siguientes son milisegundos por fotograma; menos es mejor.
Draw calls y primitivas son los últimos valores observados en cada ventana,
incluido el fondo; no son un contador exclusivo de los seis personajes.

| Condición | Media | p50 | p95 | p99 | Máximo | Draw calls | Primitivas |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Fondo fresco | 2,920 | 2,558 | 8,841 | 9,683 | 10,600 | 4 | 8 |
| Seis mallas estáticas | 3,335 | 2,997 | 9,957 | 10,931 | 12,104 | 16 | 40 808 |
| Rig actual, material original | 3,317 | 2,934 | 9,898 | 10,620 | 12,061 | 16 | 40 808 |
| Rig control A | 3,416 | 2,970 | 10,099 | 10,976 | 12,026 | 16 | 40 808 |
| VAT B | 3,599 | 3,275 | 10,702 | 11,623 | 12,458 | 6 | 40 808 |
| Híbrido: dos rigs y cuatro VAT | 3,517 | 3,133 | 10,441 | 11,234 | 12,887 | 10 | 40 808 |
| VAT B, orden inverso | 3,562 | 3,289 | 10,598 | 11,304 | 13,268 | 6 | 40 808 |
| Rig A, orden inverso | 3,447 | 2,918 | 10,192 | 11,318 | 13,087 | 16 | 40 808 |

No hubo fotogramas de más de 33 ni 50 ms en estas ocho muestras. Todos los
máximos medidos quedan por debajo de los 16,67 ms de un presupuesto de 60 FPS.
Esto demuestra margen para **estos seis modelos en este laboratorio**,
durante estas muestras. No demuestra 60 FPS en La Habana, con MetaHumans,
con otros encuadres o con una partida completa en movimiento.

## CPU del callback de animación

Son tiempos síncronos de `ModelFixture.tick`, medidos alrededor de esa llamada.
No incluyen todo el motor, la actualización nativa posterior del Skeleton,
la GPU ni el tiempo completo por fotograma. El p50 bajo del rig control
refleja que muchos fotogramas no tienen una actualización de pose a 30 Hz.

| Condición | CPU media | CPU p50 | CPU p95 | CPU máximo |
| --- | ---: | ---: | ---: | ---: |
| Fondo fresco | 0 | 0 | 0 | 0 |
| Seis mallas estáticas | 0 | 0 | 0 | 0 |
| Rig actual, material original | 0,071538 | 0,054 | 0,191 | 0,565 |
| Rig control A | 0,041313 | 0,004 | 0,326 | 0,754 |
| VAT B | 0,029932 | 0,026 | 0,055 | 0,201 |
| Híbrido | 0,045847 | 0,026 | 0,176 | 0,818 |
| VAT B, orden inverso | 0,029152 | 0,026 | 0,054 | 0,147 |
| Rig A, orden inverso | 0,042729 | 0,004 | 0,329 | 0,793 |

El contador `pose_updates` corresponde al controlador canónico del fixture;
su valor cero en la referencia `rig_current` no significa que su `_process`
real haya dejado de actualizar el personaje.

## Interpretación del par rig/VAT

- Primer par: **3,416 → 3,599 ms**, aproximadamente **5,35 % más tiempo** con VAT.
- Orden inverso: **3,447 → 3,562 ms**, aproximadamente **3,31 % más tiempo**.
- Promediando las dos medias de cada técnica: rig **3,432 ms**, VAT **3,580 ms**;
  el tiempo de VAT es aproximadamente **4,3 % mayor**.
- El p95 también empeora en ambos pares. La reducción de draw calls
  **16 → 6** no se traduce aquí en una reducción del tiempo total.
- El callback ahorra aproximadamente **0,0125 ms** de media por fotograma
  entre las dos parejas. Su reducción relativa no debe presentarse como una
  mejora de FPS del mismo porcentaje.
- El híbrido no gana en su única ventana: sus 3,517 ms quedan por encima de
  las dos medias del rig control. Esa única muestra no establece un resultado
  universal para todos los repartos de rigs y VAT.

La implementación VAT interpola dos fotogramas de tres texturas por vértice:
posición, normal y tangente. Son seis lecturas de textura en el shader y un
payload adicional de datos animados. El muestreo, acceso a memoria y coste
deformador son **posibles explicaciones** del resultado. No se midió una
temporización de GPU que permita atribuir causalidad o afirmar saturación
de ancho de banda. La CPU del callback tampoco identifica por sí sola el
cuello de botella completo.

## Memoria y preparación

Las texturas usan RGBA32F, sin mipmaps, y mantienen tangentes para conservar
el mapa normal. El tamaño nominal de los tres conjuntos es:

`4158 vértices × 120 fotogramas × 16 bytes × 3 = 23 950 080 bytes`

Son **23,95 MB decimales, aproximadamente 22,84 MiB**, compartidos por las
instancias. No se multiplican por seis. Tampoco son una medición aislada
de VRAM: faltan materiales, mallas, almacenamiento interno, alineamiento y
otros recursos del controlador. Los formatos pueden optimizarse después,
pero esta prueba no demuestra qué ganancia produciría hacerlo.

Los monitores globales del proceso informaron:

| Etapa | Memoria estática | Texturas de render | Buffers de render | Vídeo de render |
| --- | ---: | ---: | ---: | ---: |
| Fondo, antes de crear modelos | 37 245 404 B | 24 165 315 B | 17 062 276 B | 41 227 591 B |
| Seis rigs preparados, antes de VAT | 39 916 031 B | 40 967 103 B | 33 960 728 B | 74 927 831 B |
| Rigs y representaciones horneadas preparados | 40 199 893 B | 72 885 951 B | 34 342 984 B | 107 228 935 B |

El pico del monitor de memoria estática durante preparación fue
170 318 327 B. Estos monitores pueden tener retardo o contabilidad incompleta
del controlador. Sus diferencias entre etapas no equivalen a una auditoría
aislada del consumo de cada representación.

Las representaciones permanecen **todas residentes** durante los casos
medidos, aunque se oculte la que no se dibuja. Por tanto no se presentan
las lecturas constantes de memoria entre modos como un ahorro de RAM de VAT.
Las copias CPU de las imágenes de autoría se liberaron antes de medir.
El bake y sus readbacks no ocurren durante reproducción; su coste de
preparación queda fuera de las cifras de fotogramas. El laboratorio no
demuestra una mejora de la primera carga de un modelo.

## Validación de datos y de imagen

La validación vuelve a solicitar ocho poses conocidas de manera independiente
del recorrido de bake y compara los nuevos snapshots del esqueleto contra
las imágenes leídas de las ImageTexture subidas al renderizador:

- **33 264 vértice-fotogramas comprobados**; máximo error de posición, normal y
  tangente registrado: **0** en esas claves.
- Cero direcciones N/T demasiado cortas y cero errores de direccionamiento UV2.
- Movimiento máximo respecto de la primera pose: aproximadamente **0,3753 m**.
- UV originales, índices y colores coinciden entre fuente, bake y malla estática.

Ese resultado verifica datos en claves. No prueba que interpolar vértices
entre claves sea idéntico a interpolar un esqueleto, ni verifica por sí solo
la ruta real del shader o la calidad perceptiva del movimiento.

Se añadió por ello un gate de imágenes por personaje, con regiones de cabeza
y torso/piernas y máscara de fondo. Se comparan capturas de pose fija a
0,4 s y una pose entre claves a 0,375 s. El criterio de error medio RGB
normalizado es deliberadamente conservador: **0,08**. Es un detector de
regresiones visuales grandes, no una prueba de identidad visual.

Los primeros controles detectaron una cabeza negra en VAT. Las UV, normales,
tangentes y colores de la malla eran correctos, y el defecto seguía presente
en el diagnóstico de albedo sin iluminación. La cabeza utiliza color de
vértice en su material; el cuerpo no. En esta ruta Compatibility fue necesario
habilitar explícitamente el buffer de color del MultiMesh y fijar cada
instancia a blanco neutro. Se conservaron los colores de vértice originales.

- Control negativo: [vat-image-gate-negative.log](../vat-image-gate-negative.log)
  y [JSON](../vat-image-gate-negative.json), cabeza con MAE **0,12546** y gate rechazado.
- Control corregido: [vat-image-gate-positive.json](../vat-image-gate-positive.json),
  cabeza con MAE máximo **0,01814**, gate aprobado y cero errores del motor.
- En la corrida completa: material original frente a PBR común, cabeza
  hasta **0,00673** y cuerpo hasta **0,01032**. Rig frente a VAT en clave:
  cabeza hasta **0,01814**, cuerpo hasta **0,05088**. Son diferencias existentes;
  no debe afirmarse que ambas representaciones producen píxeles idénticos.

El benchmark conservado usa la versión corregida. Los estados con cabeza
negra solo sirven de controles diagnósticos, no de resultados de rendimiento.

## Procedencia de la implementación

Se aprovecharon y adaptaron implementaciones MIT existentes:

- Flujo de bake de Galamil Games, commit
  `3f423c6b7aa2897b7d7b24e710e482dd85ac3120`:
  [repositorio original](https://github.com/GalamilGames/godot-vertex-animation-plugin).
- Reproducción interpolada y metadatos por instancia de Antz, commit
  `99ca132d77b98b6d1451ac24aa974d71ff21aba7`:
  [repositorio original](https://github.com/antzGames/Godot_Vertex_Animation_Textures_Plugin).

Los originales fijados y sus licencias están en
`game/tests/vat_lab/third_party`. El adaptador sustituye AnimationPlayer por
nuestro callback procedural, mantiene cada superficie/material y captura
posiciones, normales y tangentes en coordenadas locales del actor. Se describe
en [VAT_PIPELINE.md](../game/tests/vat_lab/VAT_PIPELINE.md).

**No es una prueba del plugin de editor sin modificar ni de sus benchmarks
publicados.** No se instaló un plugin global en el juego principal. Tampoco
hay IK, ragdoll, mezcla entre clips ni interacción dinámica en el camino VAT
de este experimento.

Implementación local para inspección:
[laboratory.gd](../game/tests/vat_lab/laboratory.gd),
[model_fixture.gd](../game/tests/vat_lab/model_fixture.gd),
[vat_baker.gd](../game/tests/vat_lab/vat_baker.gd) y
[vat_material.gdshader](../game/tests/vat_lab/vat_material.gdshader).

## Procedimiento reproducible

El launcher [run_vat_lab.ps1](run_vat_lab.ps1) usa el proyecto QA ya preparado
`C:\mycity-review\vat-lab` y exige exactamente el perfil
`MyCityReview/VATLaboratory`. Rechaza procesos Godot activos, conserva el
registro completo y genera una carpeta nueva con manifest y artefactos.
No crea proyectos ni copia/restaura checkpoints. Cada RunName debe ser nuevo.

Desde PowerShell:

```powershell
& C:\mycity\tools\run_vat_lab.ps1 -Mode Validate -RunName validacion-local-01
& C:\mycity\tools\run_vat_lab.ps1 -Mode Lab -Seconds 12 -RunName laboratorio-local-01
```

`Validate` hornea y valida antes de medir; `Lab` vuelve a preparar el fixture
y ejecuta las ocho condiciones. Ambas requieren un renderizador GL real.
Para revisar únicamente PNG ya existentes se dispone de
`--vat-image-check-only` en `laboratory.gd`; ese análisis sí admite headless.
El registro completo del benchmark es
[vat-lab-benchmark.log](../vat-lab-benchmark.log).

El launcher ofrece también `City` para un modo por proceso y `CitySequence`
para exploración. La secuencia comparte una ciudad que sigue evolucionando:
sus condiciones no son estados físicos independientes restaurados. No se
utilizará como sustituto de un control independiente si el resultado requiere
una comparación causal más estricta.

## Exploración dentro de La Habana

Evidencia conservada: [secuencia y resultados](../vat-lab-runs/city-exploratory-20261201-v2/vat_city_sequence.json)
y [manifest del launcher](../vat-lab-runs/city-exploratory-20261201-v2/manifest.json).
El proceso terminó con código 0, cero errores de motor y los tres JSON de
partida/geografía del perfil QA sin cambios.

Se utilizó Main real a **1920 × 1080**, física de 60 Hz, controles inactivos,
tráfico y peatones activos. La red preparada tiene 23 679 nodos. Tras su
preparación hubo 18 s de calentamiento de simulación y 4 s de activación por
modo, antes de cada muestra de 12 s. Bake, carga, capturas y preparación de
navegación quedan fuera de las ventanas medidas.

La fila de seis se sitúa frente a la casa sobre pavimento existente, con
separación de unos 0,9 m. Se verificaron suelo, ausencia de calzada y obstáculos,
rayos de visibilidad y encuadre sin solapamiento entre las cajas de los seis
fixtures ni bandas del HUD. El frente mide 5,837 m; en el preflight los cuerpos
aparecen completos, de unos 230 píxeles de altura. Durante la simulación un
ciudadano ambiental tapa parcialmente al segundo en algunas capturas; no se
garantiza ausencia de oclusiones dinámicas. No se modificaron edificios ni se
añadieron colliders.
Ver [preflight de colocación](../vat-city-layout.json).

**Son seis visuales adicionales a los actores de la ciudad**, no una ciudad
limitada a seis humanos en total. No participan en navegación, colisiones,
grupos de ciudadanos ni cupos del streamer. El caso `empty` oculta esos seis,
pero conserva sus representaciones y texturas cargadas; mantiene los
personajes originales y la simulación.

| Caso de ciudad | Media ms | FPS medios derivados | p95 ms | p99 ms | Máximo ms | Frames > 50 ms | Draw calls al final |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Ciudad sin los seis visuales extra | 18,736 | 53,4 | 29,947 | 34,958 | 49,705 | 0 | 1454 |
| Ciudad + seis rigs control | 22,691 | 44,1 | 37,644 | 50,518 | 80,730 | 7 | 1607 |
| Ciudad + seis VAT | 23,370 | 42,8 | 40,164 | 50,502 | 67,520 | 7 | 1597 |
| Ciudad + dos rigs y cuatro VAT | 29,044 | 34,4 | 66,590 | 103,216 | 125,067 | 33 | 1601 |

Esta es una **secuencia exploratoria en una ciudad que evoluciona**, no un
control causal entre cuatro estados idénticos. Entre muestras cambian los
vehículos (25 → 26), peatones normales (30/31), visuales urbanos (18 → 20),
ventas y geometría visible. El salto de draw calls de 1454 a 1607 no procede
únicamente de añadir los seis rigs: su incremento esperado es doce llamadas,
y la infraestructura/visibilidad urbana también cambió. No atribuir a VAT
los cambios de coste de Main ni el resultado peor del híbrido.

La CPU síncrona del fixture fue 0,2163 ms por fotograma en rig y 0,0220 ms
en VAT en esas ventanas. Son llamadas pequeñas respecto del fotograma
completo y la frecuencia de actualizaciones de pose es fija a 30 Hz: su
media por fotograma varía también con el número de fotogramas renderizados.
Este dato no demuestra por sí solo una mejora global de rendimiento.

En este encuadre, incluso el caso sin los seis extras superó los 16,67 ms
de media y de p95. Por tanto **no se alcanzaron 60 FPS estables en la ciudad**.
Las muestras no identifican por sí solas un único cuello de botella urbano.
La evidencia controlada A/B+B/A del laboratorio favorece el rig y la
exploración de ciudad no aporta una señal que justifique adoptar VAT.
No se ejecutaron más controles independientes para perseguir una ganancia
que estas pruebas no mostraron; no se presenta un porcentaje causal de
aceleración o ralentización de VAT dentro de la ciudad.

Las capturas se revisaron visualmente:
[seis rigs en la ciudad](../vat-lab-runs/city-exploratory-20261201-v2/vat_city_01_rig.png)
y [seis VAT](../vat-lab-runs/city-exploratory-20261201-v2/vat_city_02_vat.png).

### Aislamiento y guardado

Los 74 scripts raíz del juego principal conservan sus hashes iniciales.
Las 32 partidas originales comprobadas también permanecen intactas. La
implementación nueva está en `game/tests/vat_lab` y el launcher de pruebas.
El perfil de todas las pruebas es `MyCityReview/VATLaboratory`.

Un primer intento de ciudad fue rechazado antes de medir porque la fila
propuesta exigía un ancho de fachada mayor que el real. Además, el manifest
detectó una escritura en el checkpoint **copiado de QA** durante `Main._ready`,
antes de desactivar la persistencia. No se trató de una partida original.
Se conservó ese estado como evidencia y se restauró exclusivamente la copia
QA desde el checkpoint inicial.

Para preservar también las escrituras de arranque se añadió una guarda
**solo en `C:\mycity-review\vat-lab\business_ledger.gd`**: con
`--vat-read-only-checkpoint` y el perfil VATLaboratory, `save_game()` no escribe.
La lectura y los cambios en memoria siguen funcionando. No se modificó
`game/business_ledger.gd`. El runner y el launcher exigen esa protección para
las pruebas de ciudad. [checkpoint_guard_test.gd](../game/tests/vat_lab/checkpoint_guard_test.gd)
verificó carga real, cambios en memoria y ausencia de escritura tras
save/autosave/flush: [registro PASS](../vat-checkpoint-guard.log).
La corrida final conserva idéntico el hash inicial del checkpoint.

Reproducción de la exploración:

```powershell
& C:\mycity\tools\run_vat_lab.ps1 -Mode CitySequence -Seconds 12 -RunName ciudad-local-01
```

El launcher requiere la copia QA ya preparada con su guarda; no reemplaza
archivos de producción ni restaura partidas automáticamente.

## Decisión

**Mantener el sistema esquelético actual y su LOD para este objetivo de seis
personajes.** El laboratorio no justifica sustituirlo por VAT. Conservar el
experimento permite evaluar en otro momento multitudes, formatos de textura
distintos o más clips; esas posibilidades todavía no están medidas.

La naturalidad del movimiento necesita una evaluación propia de animaciones,
transiciones y contacto. Este trabajo separa esa cuestión del coste de
reproducción. Para mejorar el juego conviene conservar los rigs interactivos
y su LOD, evaluar mejores animaciones por separado y continuar midiendo el
coste del mundo urbano. **No se activó VAT en la partida jugable.**

Artefactos del laboratorio preservados:
[carpeta de resultados y capturas](../vat-lab-runs/isolated-20261201/results.json),
[rig con material original](../vat-lab-runs/isolated-20261201/vat_lab_original_material_pose.png)
y [VAT validado](../vat-lab-runs/isolated-20261201/vat_lab_vat_common_pose.png).
