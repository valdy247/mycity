# MyCity: recuperación e integración del 4 de diciembre de 2026

## Respaldo y procedencia

Se revisaron `C:\mycity` y `C:\mycity-prueba`, ramas locales y remotas, cambios sin commit, archivos sin seguimiento, cuatro stashes, reflog y objetos no alcanzables. `mycity-prueba` es un worktree del mismo repositorio, no otro historial independiente.

Antes de integrar se creó `C:\mycity\recovery_20261204\preintegration_backup.zip`: 276.247.750 bytes, 6.619 archivos de ambos árboles e historial Git, incluidos stashes y reflog. El manifiesto contiene hashes SHA-256 por archivo. La comprobación CRC del ZIP pasó. Los directorios regenerables `.godot`, `node_modules` y `__pycache__` quedaron excluidos; los modelos fuente locales se conservaron.

La rama temporal es `integration/recovery-20261204`. El commit `61036ae40cabb6db286f48ca849b3139f10c5a4e` conserva el trabajo local sin publicar: 322 archivos modificados/añadidos. La integración incorpora `havana-frontages-v2` en `1aa381d087c9e01a897719747f583ce7f7e12e5f`, que ya contiene el `main` remoto anterior `9ea08d720ccdaca4c40df6174e8d3c671b2ef862`.

## Funcionalidades recuperadas

| Funcionalidad | Procedencia y resultado |
|---|---|
| Casa fotográfica, entrada y vecinos | `b91dd80` y `a556869` de `havana-frontages-v2`. La fachada, puerta y vivienda usan OSM `578108825`. Se conservan cuatro vecinos fotográficos y La Alborada. |
| House Ultra y Ultra Plus | `a33964d`, `e7c0454` y mejoras locales. Activos por defecto en adaptación; `--no-house-ultra` permite desactivar Ultra. Se preservan pintura, muebles, cocina, baño, televisión, alimentos e interacciones. |
| Refrigerador Haier | `d343c42` y `a12081d`: logotipo Havana Club, imanes y dos puertas. Se retiró el distintivo anterior que entraba en conflicto. |
| Interior elevado | La propiedad `inside` controla visibilidad y procesamiento. Queda oculto al salir y durante vuelo libre. |
| Reportes | Se reutiliza `tests/review_click_capture.gd`, el editor original de Codex con comentario, referencia adjunta, pausa/restauración y guardado atómico. Se añaden identificación por rayo de cámara, OSM, GPS del punto seleccionado, centro del edificio, altura, familia arquitectónica y portapapeles. El controlador de QA adopta la misma instancia. |
| Arquitectura V2 | Se conservan familias, alturas, portales, huecos empotrados, patios, pasajes, cubiertas y detalles domésticos de la rama urbana. Se retienen además Cuarta Unidad, escuelas y fachadas de Tejas locales. |
| Vegetación | Se recuperó `pilar_canopy.json` desde `mycity-prueba`: 4.883 copas estimadas. La ejecución aceptó 2.183 árboles, redujo 156 copas y rechazó 2.700 emplazamientos. Se mantienen validación volumétrica, protección de accesos y MultiMesh. |
| Comercios | Siete locales ocupan huellas OSM existentes: fábrica/MIPYME de alimentos, Taller de Ernesto, Repuestos Yoyi, Mimi, El Sol, La Esquina y La Unión. Sus entradas y aproximaciones a mostradores pasaron comprobaciones físicas con cápsula. |
| Vuelo | F, WASD, espacio, Ctrl, Shift y R; se mantienen ausencia de gravedad/colisiones, retorno, aterrizaje y distancia de inspección aérea. |
| Misiones y optimizaciones locales | Se preservan aeropuerto/Albertico, Carlos, Daniel, Yordi, Monarca, economía, guardado diferido, agrupación estática, cachés de imágenes/escena, carga por sectores y reutilización de humanos. |
| Laboratorio propio | Se conservó `reconstruction_lab`, separado del juego. Se corrigieron cierre de peticiones rechazadas y descarga de nombres exportados. Pasaron sus 18 pruebas de geometría/exportación/servidor. La interfaz del laboratorio continúa siendo experimental. |

Los mapas OSM usados en las pruebas se incorporan al control de versiones para que una copia del código conserve la misma base geográfica. La atribución de OpenStreetMap permanece en el juego. Los modelos locales ignorados por Git se conservan en disco y en el respaldo; no se sustituyen por nuevas descargas.

## Conflictos y correcciones

Se resolvieron once archivos en conflicto. `cuba_world.gd` combina la identidad fotográfica y comercios integrados con cachés y optimizaciones locales. `main.gd` conserva las interacciones locales y añade vuelo y el servicio único de reportes. `home_garage.gd` conserva las interacciones y presupuesto de sombras, elimina declaraciones duplicadas y activa la vivienda reciente. `havana_textures.gd` combina pintura mate V2 con materiales específicos de Tejas y superficies históricas. Se retienen las versiones locales de pooling/carga de humanos y escalonado de peatones. Las mejoras de poses y manos de Albertico se conservaron y probaron.

Las pruebas con el mapa completo también detectaron y corrigieron dos asignaciones condicionales incompatibles con `Array[float]`, el nombre omitido de Casa del Mimbre y una conversión de vuelo sobre un padre sin esa propiedad. La clave de caché incluye los generadores relevantes para evitar reutilizar geometría anterior a un cambio.

El ensayo anterior de Monte–Pila–Matadero se conserva bajo `--monte-pila-pilot`; no sustituye por defecto la arquitectura V2. Su prueba de 622 comprobaciones pasó con esa opción.

## Pruebas ejecutadas

- Las 71 pruebas existentes pasaron en su entorno adecuado. Las de humanos y manos físicas se ejecutaron con OpenGL real; otras usan modo headless. Las pruebas de guardado corrupto y fallos de escritura incluyen errores esperados y verifican recuperación.
- `recovery_integration_test.gd`: selección del objeto y GPS lejos del jugador, datos arquitectónicos, una sola instancia de reportes, F7, colisiones de vuelo, retorno al origen y ocultación del interior.
- `city_palette_batch_test.gd`: compatibilidad de materiales, colores por instancia/vértice, conservación en caché y comparación de píxeles con el renderizador real, con y sin textura.
- `recovery_visual_review.gd`: juego completo, casa/puerta con la misma identidad OSM, siete comercios, pasos físicos de entrada, interior, refrigerador, vuelo y un reporte real con captura/comentario/referencia/portapapeles. Se generaron trece capturas y cero comprobaciones fallidas.
- Los benchmarks cargaron copias de la partida completada y ejecutaron el juego completo. Mantuvieron dinero, inventario y progreso; solamente las copias recibieron el avance normal del reloj y sus autosaves.

Las partidas originales no se utilizaron para ejecutar pruebas. La partida fuente `AirportPlaythrough` conservó su SHA-256 `2af22c80059e49b50e219f21da5fa88bfac7a76b18fe127e82ec774d93dd3880` durante la validación.

## Rendimiento medido en esta laptop

Godot 4.7.2, Intel UHD, OpenGL Compatibility, calidad media, Ultra, viewport de 1000 × 562, VSync desactivado, misma semilla y partida copiada. Cada muestra dura 12 segundos tras calentamiento; se prepara antes la red peatonal. Se usaron perfiles separados y procesos sucesivos.

| Vista | Referencia: primera ejecución | Referencia: repetición | Integración optimizada |
|---|---:|---:|---:|
| Exterior de casa, FPS medios | 70,94 | 66,46 | 76,69 |
| Interior, FPS medios | 147,26 | 159,79 | 153,72 |

La primera referencia advirtió que faltaba importar la van; se repitió tras importar el recurso. El exterior mejoró en esta carga. El interior quedó dentro de la variación observada de la referencia; no hay evidencia de una mejora concluyente allí. La medición es una vista reproducible, no una garantía de FPS para toda la ciudad.

La primera combinación cayó a 32,56 FPS en exterior. Se corrigió agrupando materiales opacos con estado de renderizado compatible y trasladando la pintura a colores por instancia/vértice. No cambian vértices, colisiones, huellas ni calles. En la prueba exterior las llamadas de dibujo pasaron de 1.683 a 880. Se preservan los materiales dinámicos/emisivos independientes y la decodificación de colores al restaurar caché.

El contenido urbano incorpora más geometría que la referencia. La primera carga debe compilar la nueva caché; las siguientes la reutilizan. En la prueba optimizada la preparación inicial del juego con caché fue aproximadamente 15 segundos, con la red peatonal cargándose por separado.

## Pendientes y límites

No apareció `MyCity_Almendron_LOD.zip` en las ubicaciones locales revisadas. `--almendron-test` y su alternativa siguen presentes; no se sustituyó la flota ni se validaron los tres GLB ausentes.

Las alturas y detalles sin mediciones conservan estimaciones. La auditoría confirma recuperación y funcionamiento de las implementaciones existentes; no certifica la fidelidad milimétrica de cada fachada. Se ejecutaron pruebas de misiones y guardados, pero no se volvió a jugar manualmente toda la campaña de principio a fin.

La evidencia completa se conserva en `C:\mycity\recovery_20261204`: inventario Git, manifiesto, decisiones, resultados de pruebas, logs, métricas y capturas. `RECOVERY_STATUS.md` registra el estado operativo de publicación y sincronización.

## Ejecución

La rama canónica objetivo es `main`, promovida solamente después de validar y publicar. Las ramas previas y el respaldo local se conservan.

Juego con su perfil normal:

```powershell
& 'C:\Godot\godot.exe' --path 'C:\mycity\game'
```

Para continuar específicamente el perfil que se utilizaba durante las revisiones anteriores:

```powershell
powershell -ExecutionPolicy Bypass -File 'C:\mycity\tools\start_airport_review.ps1' -Playthrough -Resume
```

Ambos comandos permiten los reportes de edificios desde el juego; F7 los activa/desactiva. Las pruebas automatizadas deben continuar usando perfiles aislados, no la partida del jugador.


## Correcci?n posterior: La Alborada y vecinos

La revisi?n de la captura del jugador detect? una omisi?n de esta integraci?n:
se hab?a conservado el generador antiguo de los cuatro vecinos de la casa.
El recorte de aceras dejaba seleccionados frentes demasiado cortos en La
Alborada y el edificio celeste. Se restauraron el ajuste seguro de las huellas
y los detalles originales del respaldo local `61036ae`. Pasaron ocho pruebas
pertinentes, la revisi?n visual antes/despu?s y 36 consultas f?sicas de paso
por los portales. La auditor?a ahora forma parte de `*_test.gd`. Los detalles
y las medidas constan en [ALBORADA_REFERENCE.md](ALBORADA_REFERENCE.md).
El benchmark de arriba corresponde a la integraci?n anterior a esta correcci?n.
