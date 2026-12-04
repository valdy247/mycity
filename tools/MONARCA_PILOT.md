# El Monarca: prototipo local

El Monarca es un NPC con identidad propia. Este piloto no sustituye al
protagonista ni a los habitantes actuales.

## Rostro personalizado a partir de las fotos del usuario

Actualización del 2 de diciembre de 2026: el prototipo actual adapta el rostro
a las ocho fotografías que el usuario envió en este chat. Se modifican la
geometría de la cabeza y su textura; se conserva el vestuario, la gorra y el
resto del cuerpo. El parecido es una aproximación artística, no un escaneo.
La textura se editó con **image_gen integrado**, tomando las fotos 3, 4, 5 y
8 como referencias de identidad. No se añadieron los auriculares de las fotos.

- Textura seleccionada: `game/characters/monarca/textures/head_personal_v2.png`.
- Textura de autoría activa: `game/characters/monarca/textures/head.png`.
- Prompt completo y modo: [monarca_personal_head_prompt.txt](monarca_personal_head_prompt.txt).
- Modelo activo: `game/characters/monarca/monarca_mobile.glb`.
- Fuente editable: `assets/characters/monarca/monarca_source.blend`.
- Copia anterior: `C:\mycity-backups\monarca-before-personal-face`.

La versión personalizada ocupa **2.902.464 bytes**: mantiene 7.889 triángulos,
52 articulaciones, dos materiales opacos, dos atlas PNG de 1024² y cero morph
targets. Cuenta 4.876 vértices de renderizado: 36 duplicados adicionales separan
el tono oscuro del iris del blanco del ojo, sin añadir triángulos ni materiales.
La comparación binaria con la copia anterior confirma que todo el cuerpo,
las matrices de bind y las muestras de ambas animaciones se conservan. En cada
esquina de los triángulos se mantienen UV y pesos de piel, incluso donde cambia
la numeración de vértices del ojo. En la cabeza cambian posiciones, normales,
algunos colores de vértice y la imagen de color.

**Validación de esta versión:** las 33 comprobaciones CPU del actor pasan
con cero fallos y cero errores de Godot. Registro:
`C:\mycity-review\monarca-preview\monarca-personal-actor-final.log`.
Los informes comparables son `face_original_baseline.json` y
`face_personal_final.json`, en `C:\mycity-review\human-mobile-pilot`.
Además de la carga del actor, la inspección encuentra todos los atributos
finitos, índices dentro de rango, pesos normalizados y cero triángulos
degenerados. Se revisaron en Godot cuatro ángulos del rostro y ocho poses de
la caminata. Las capturas del rostro están en
`assets/characters/monarca/previews`; las poses se guardan en `user://` como
describe la opción `-MotionReview` más abajo.
Las comprobaciones CPU no evalúan el parecido ni sustituyen esa revisión
visual. El benchmark que figura al final pertenece al piloto anterior y no
constituye una medición nueva de este rostro.

Para empezar mirando el rostro, el lanzador admite `-FaceView`. El modo
`-FaceReview` genera vistas del rostro para su revisión; ambos pertenecen
al visor aislado y no cambian una partida.

## Archivos

- Activo: `game/characters/monarca/monarca_mobile.glb` y sus texturas locales.
- Actor reutilizable: `game/characters/monarca/monarca_actor.tscn`.
- Visor: `game/tests/monarca_preview.gd`.
- Lanzador: `tools/start_monarca_preview.ps1`.

La inspección del piloto personalizado con `COLOR_0` registra 7.889 triángulos, 4.876 vértices de
renderizado, 52 articulaciones, cero morph targets y dos materiales opacos.
Ambos atlas son PNG de 1024 × 1024; el GLB ocupa aproximadamente 2,9 MB.
Quieto dura 2,4 s y Caminar 1 s. Estos recuentos describen el activo; su
apariencia y su export final se comprueban por separado.

La base corporal procede del Rocketbox local bajo licencia MIT; se conserva
`game/characters/monarca/LICENSE_ROCKETBOX.txt`. La adaptación de cabeza es
una interpretación de las referencias del usuario, sin afirmar que sea un
escaneo. La guía de generación está en
[monarca_head_prompt.txt](monarca_head_prompt.txt).

La geometría se prepara con `tools/build_monarca_geometry.py` y las
animaciones nativas con `tools/animate_monarca.py`. Se conserva el archivo
editable `assets/characters/monarca/monarca_source.blend`. La exportación usa
texturas PNG recién guardadas y reempaquetadas para evitar reutilizar bytes
de imágenes anteriores a su redimensionado. Exporta también `COLOR_0` para
los tonos de ropa y accesorios. El visor y la plantilla del actor activan
`vertex_color_use_as_albedo` una vez en sus materiales nativos; así se aplican
los colores por vértice junto con el atlas, sin cambiar materiales por cuadro.
`textures/.gdignore` mantiene los atlas de autoría fuera de la importación y
exportación duplicadas; las dos imágenes necesarias están embebidas en el GLB.

## Abrir el visor

```powershell
& 'C:\mycity\tools\start_monarca_preview.ps1'
```

El lanzador prepara `C:\mycity-review\monarca-preview` con el perfil
independiente `MyCityReview/MonarcaPilot`. No copia partidas. `-PrepareOnly`
prepara archivos sin abrir una ventana; omite copias de archivos sin cambios.

Controles: **1** quieto, **2** caminar, **Espacio** alternar, **A/D** girar,
**Z** cuerpo/rostro, **rueda** acercar/alejar y **Esc** salir.

`-CaptureOnce` guarda `user://monarca_body.png`; `-CaptureFace` guarda
`user://monarca_face.png`. Se pueden combinar. `-Benchmark` mide 180 cuadros
de Caminar después de 3 segundos de calentamiento, con VSync desactivado.
Imprime media, p95, dibujos, triángulos y memoria estática. Son medidas del
estudio aislado; no representan el rendimiento de una multitud en la ciudad.

`-MotionReview` guarda ocho vistas de la marcha: cuatro fases del ciclo,
primero de frente y después de perfil. Los archivos son
`user://monarca_walk_front_0.png` a `front_3.png` y
`user://monarca_walk_side_0.png` a `side_3.png`. El informe
`user://monarca_motion_review.json` incluye la altura mínima de la malla en
cada pose. Este modo de diagnóstico mide poses congeladas; el visor
interactivo no añade ese horneado por cuadro.

El visor usa directamente los clips nativos Quieto/Idle y Caminar/Walk.
Normaliza a 1,8 m mediante una medición de la pose inicial, sin hornear la
malla durante cada cuadro. El actor reutilizable conserva la escala y el
origen del GLB exportado: pies en y=0 y frente hacia Godot +Z.

## Instanciar el actor

```gdscript
const Monarca = preload("res://characters/monarca/monarca_actor.tscn")
var npc = Monarca.instantiate()
npc.set_walking(true, 1.0) # También se admite antes de entrar al árbol.
add_child(npc)
npc.set_walking(false)
```

La importación prepara una escena compartida en memoria. Cada actor conserva
su propio Skeleton3D, AnimationPlayer y estado de animación; comparte las
mallas y materiales. No añade un controlador por cuadro ni colisiones: el
futuro padre de gameplay conserva esa responsabilidad. Declara autoridad
visual con el grupo `mycity_humanoid_visuals` y no crea un CityHumanStream.

Comprobación de importación, caché, controles e independencia de dos actores,
cuando el GLB ya esté preparado:

```powershell
& C:\Godot\godot.exe --headless --path 'C:\mycity-review\monarca-preview' --script res://tests/monarca_actor_test.gd
```

La prueba headless no valida apariencia, deformación renderizada ni FPS.

El actor abre el GLB original mediante GLTFDocument. Si un proyecto exportado
solo conserva el recurso remapeado, dispone de una ruta alternativa mediante
ResourceLoader. Esa ruta está implementada, pero no se ha validado todavía
con un build exportado.

## Validación histórica del piloto anterior a la personalización

2 de diciembre de 2026: **33 comprobaciones CPU aprobadas, cero fallos y cero
errores de Godot**. Incluyen dos actores con recursos compartidos y animación
independiente, peticiones anteriores a `_ready`, cambio de velocidad sin
reiniciar el ciclo, atlas decodificados a 1024² y colores `COLOR_0` activos.

El GLB comprobado ocupa 2.880.552 bytes. Su inspección binaria está en
`C:\mycity-review\monarca-preview\monarca-final-metadata.json`. El registro CPU
es `monarca-actor-final-verified.log`, en la misma carpeta.

Una corrida de OpenGL real, Compatibility, con ventana solicitada de
1000 × 650, cuerpo completo y Caminar produjo:

| Medida del estudio | Resultado |
| --- | ---: |
| Cuadros medidos después de 3 s de calentamiento | 180 |
| Tiempo medio por cuadro | 0,6444 ms |
| p95 | 1,027 ms |
| Llamadas de dibujo del cuadro | 9 |
| Primitivas del cuadro | 8.223 |
| Memoria estática reportada por Godot | 37.446.906 bytes |

Equipo: Intel Core i3-1125G4 e Intel UHD Graphics, Godot 4.7.2 y OpenGL 3.3.
UnrealEditor y UnrealTraceServer permanecían abiertos; no se cerraron para
medir. VSync y límite de cuadros estaban desactivados durante la muestra;
las sombras del estudio permanecían desactivadas. El proceso se inició con
WindowStyle Hidden, usando el renderizador OpenGL real, sin `--headless`.

El registro es `C:\mycity-review\monarca-preview\monarca-benchmark-final.log`.
Los dibujos, primitivas y memoria incluyen el estudio y su interfaz. La
memoria estática no representa la VRAM ni el coste exclusivo del personaje.
Esta muestra breve de un actor no permite calcular los FPS de la ciudad ni
la capacidad de una multitud, y no constituye una comparación con otro modelo.
