# Auditoría inicial: aeropuerto → primera misión de Albertico

Fecha: 30 de noviembre de 2026. Proyecto local MyCity, Godot 4.7.2,
renderer GL Compatibility e Intel UHD.

Alcance: lectura del código y metadatos de modelos, registros previos y
documentación oficial. No se ejecutó una partida completa, no se modificó
jugabilidad y no se reiniciaron ni cambiaron guardados. Las hipótesis de coste
deben confirmarse con perfiles del recorrido; los tiempos de las vistas de
fachadas no representan el rendimiento de una misión con personajes.

## Recorrido que debe evaluarse

| Tramo | Mejora visual que revisaría | Medición o revisión técnica |
| --- | --- | --- |
| Llegada, cola y migración | Encuadre, rostro de agente, manos y entrega del pasaporte; luz y contacto con suelo | Carga inicial de humanos, coste de modelos cercanos y de animación |
| Cinta, carrito y maletas | Agarre, peso y apoyos; objetos que atraviesan manos/cuerpo | Nodos/listones de cinta, colisiones e interacción |
| Equipaje y taxi | Agarre al cargar, manos al volante, postura sentada y continuidad del chofer | Transparencias, geometría del taxi y cambio de escena |
| Viaje y llegada a casa | Continuidad de escala, taxi, maletas, cámara y luz | Fin de precarga, construcción restante de ciudad, primer fotograma controlable |
| Dormir, aseo y primera visita | Manos en primera persona, espejo/rostro, miradas y entrega de maletas | Simulación exterior durante interiores y actores fuera de cámara |
| Limpieza, visita y MIPYME | Animación de Albertico y vendedor, conversación y cajas | Importación inicial, rutas y modelos residentes de historia |
| Regreso, frío, mesa y cierre | Manos al cargar, apoyos, movimiento compartido y cámara final | Recuperación de objetos, persistencia y liberación de recursos al terminar |

La continuación del aeropuerto usa `arrival_story.gd` → `morning_story.gd` →
`investment_story.gd`. Su final en `investment_story.gd:1177` fija `ledger.stage=4`
y `investment_complete=true`. La misión antigua de `albertico_story.gd` tiene
otros productos y termina con apretón de manos; también debe conservarse, pero
no sustituye la prueba de la ruta actual del aeropuerto.

## Hallazgos confirmados

### Personajes y animación: primera prioridad visual

Inspección directa de los GLB locales (mallas base del archivo, no un perfil GPU):

| Modelo | Triángulos | Materiales | Articulaciones | Clips incorporados |
| --- | ---: | ---: | ---: | ---: |
| Albertico | 7520 | 2 | 80 | 0 |
| Chofer | 7588 | 3 | 80 | 0 |
| Agente de migración | 8966 | 3 | 80 | 0 |
| Jugador, human_realistic | 7364 | 3 | 80 | 0 |
| Daniel | 8684 | 3 | 80 | 0 |

No son mallas geométricamente enormes. No hay evidencia para atribuir el mal
aspecto únicamente al número de polígonos. El adaptador en
`daniel_humanoid.gd:220–223` detiene/desactiva los AnimationPlayer importados y
transfiere poses procedurales a huesos. Los protagonistas se muestrean a 30 Hz.
Introducir otro modelo no activa automáticamente un sistema de animación mejor.

Las conversaciones de `investment_story.gd:226–244` y `morning_story.gd:429–437`
usan oscilaciones para boca/cabeza. Revisaría primero mirada, respiración/reposo,
andar, sentarse, recoger/cargar y contactos de manos/pies. Las manos del aseo
(`morning_story.gd:205–279`) son una representación independiente: cambiar el
cuerpo no las reemplaza.

### Carga y rendimiento

- `daniel_humanoid.gd:180–205` lee GLB, genera escenas y crea caché durante el
  primer uso. `:150–178` puede descomprimir y reducir texturas a 1024. Preparar
  modelos y materiales durante importación/edición es un candidato para reducir
  tirones; falta medir su coste real de arranque.
- Ya se comparten escenas, materiales y texturas del aeropuerto. Se actualizan
  poses de secundarios a 15/6 Hz y se filtran por distancia/frustum. Conservar
  estas mejoras. No se rehace la malla deformada en CPU durante cada movimiento.
- El aeropuerto espera a completar su cola de 18 humanos antes de levantar la
  pantalla de carga. Conviene comparar arranque frío y caliente y decidir qué
  secundarios necesita realmente el primer encuadre.
- Reducir frecuencia de poses no equivale a tener LOD geométrico. Los extras
  necesitan representaciones simplificadas; no deben recibir el mismo coste
  facial y de pelo que un protagonista de conversación.
- En `main.gd:2022–2031` siguen actualizándose ciudad, guaguas, taxis, tráfico y
  peatones durante el prólogo, incluidos sueño e interiores. Medir y reducir la
  frecuencia de lo lejano manteniendo reloj, rutas y estado de misión; no detener
  indiscriminadamente los vehículos que sostienen la historia.
- Los actores prioritarios eluden los límites ambientales y parte del filtro por
  distancia. Revisar residencia y animación cuando ya no participan en el plano
  antes de incorporar modelos más pesados.
- La precarga de `airport.gd:2523` prepara mapa/calles/texturas y solicita la
  escena; comienza al abordar. Todavía existe trabajo de inicialización al entrar
  en `main`. Medirlo separado de la precarga.
- La terminal y el taxi tienen muchos nodos pequeños. La cinta actualiza 84
  listones; MultiMesh y agrupación de arquitectura estática son candidatos si el
  perfil confirma coste CPU/draw calls, no mejoras de FPS garantizadas.

### Continuidad y seguridad de la misión

El chofer se reconstruye al llegar a casa y se escala a .74 para sentarlo
(`arrival_story.gd:354–365`). Revisar proporciones y manos al volante al entrar y
salir. La carga de maletas/cajas debe conservar propietario, destino y estado al
reintentar un paso. El bloqueo de objetos domésticos previamente comunicado
sigue siendo una prueba prioritaria. `G` ya solicita acciones de carga fuera de
casa (`main.gd:1122`); no debe reasignarse sin revisar ese flujo.

No usar `--new-story` sobre los guardados reales para la auditoría: el arranque
llama al reinicio del juego. El recorrido de validación debe usar datos de prueba
independientes y comprobar reanudación en migración, maletas, llegada, compra,
descarga, mesa y cierre.

## MetaHuman: propuesta honesta

MetaHuman puede servir para crear el personaje fuente. El juego sigue en Godot.
La integración requiere preparar malla/esqueleto, materiales, pelo y animaciones;
nuestro importador GLB no ejecuta por sí mismo Blueprints o RigLogic de Unreal.
El modo UE Optimized produce recursos para Unreal y no es por sí solo un export
listo para Godot.

Epic recomienda para Creator/Animator 32 GB RAM y GPU de clase RTX 3070/RX 6800 XT
con 8 GB VRAM. Intel UHD queda muy por debajo de esa GPU de referencia: comprobar
la instalación es posible, pero no prometer autoría fluida o personajes
cinematográficos completos en esta laptop.

Propondría un piloto de **Albertico**: conservar una versión de respaldo, crear
un rostro/cuerpo que guste al usuario, preparar una variante de juego con pelo
de malla o tarjetas, texturas contenidas, pocos materiales y LOD; adaptar sus
animaciones y probarlo solo, con dos interlocutores y durante la misión. Elegir
el presupuesto final según GPU/CPU medidos. Después decidir sobre agente,
chofer y protagonista; los pasajeros/peatones mantienen perfiles más baratos.

La exportación y conversión debe validarse en un archivo GLB de prueba antes de
sustituir personajes existentes. No equivale a arrastrar un MetaHuman completo
desde Unreal al proyecto.

Fuentes oficiales consultadas:

- [Requisitos de MetaHuman](https://dev.epicgames.com/documentation/metahuman/metahuman-hardware-requirements-in-unreal-engine?lang=en-US)
- [Ensamblado y niveles de optimización](https://dev.epicgames.com/documentation/en-us/metahuman/assembly?application_version=5.7)
- [Exportación para flujos externos](https://dev.epicgames.com/documentation/metahuman/metahuman-creator-export-tool-in-unreal-engine)
- [Formatos de importación de Godot](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html)

## Orden de trabajo propuesto

1. Preparar perfil de prueba y capturar tiempos de fotograma/percentil 95,
   llamadas de dibujo, memoria y pausas de carga en puntos fijos del recorrido.
2. Crear piloto visual/animado de Albertico en una escena pequeña, con la misma
   iluminación de destino; no reemplazar toda la población.
3. Preparar importaciones y texturas fuera de la partida; ajustar actualización
   de simulación y actores fuera del plano según perfiles.
4. Revisar por pantalla cada interacción del recorrido, con cámaras de diálogo,
   agarres, iluminación, audio y continuidad. Mantener cambios medidos y acotados.
5. Validar la misión completa y la reanudación antes de ampliar la renovación de
   personajes.
