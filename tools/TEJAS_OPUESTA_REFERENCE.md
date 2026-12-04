# Esquina frente a Tejas — referencia y reparación de geometría

Referencia: fotografía aportada por el jugador y mapa OSM local del proyecto.
Es la esquina frente a la cafetería Esquina de Tejas que queda a la derecha
al llegar por Calzada de Diez de Octubre y doblar hacia Monte/Máximo Gómez.
El vértice principal está en torno a **23.1175230, -82.3701197**.

| Huella OSM | Función en la reconstrucción |
| --- | --- |
| `397336695` | Esquina principal: masa gris alta escalonada, arcada gris por Monte, portal azul recogido y comercio verde con toldo por Diez de Octubre. |
| `668462303` | Ala tradicional de dos plantas por Monte, con altura estimada de 7,65 m. Es un volumen diferenciado de la masa gris alta. |
| `668462304` | Quiosco blanco adosado y continuación baja verde hacia la derecha, siguiendo Diez de Octubre, con altura estimada de 3,30 m. |

Las alturas y proporciones verticales se estiman visualmente a partir de una
sola foto; no son mediciones de fotogrametría. Esta versión interpreta sus
rasgos y volúmenes; no constituye una copia exacta ni una correspondencia
píxel a píxel. Las etiquetas OSM `layer` no equivalen a plantas ni proporcionan
alturas. Se conserva la huella exterior segura de cada edificio: el portal
y el puesto bajo el toldo se retranquean
hacia dentro. No se amplía superficie sobre la calle ni la acera. La cafetería
`360422640`, al otro lado, mantiene su perfil propio.

## Rasgos de la foto

- Planta baja verde lima con zócalo rojizo de ladrillo y pequeños huecos altos.
- Portal azul recogido en el vértice, pilares y comercio interior oscuro.
- Arcada gris por Monte y ala tradicional contigua de dos plantas.
- Toldo de franjas claras y verdes sobre el puesto retranqueado.
- Quiosco blanco adosado y tienda verde baja en la continuación.
- Masa residencial alta gris/beige detrás, escalonada: cuerpo superior hasta
  9,75 m y remate parcial hasta 10,65 m; huecos de ventana y desgaste de revoco.
- Tanques azules y oscuros sobre las cubiertas.

La implementación está en `game/tejas_opposite_facade.gd`, integrada mediante
`game/real_facades.gd`. Reutiliza materiales y textura procedural, agrupa
piezas estáticas y retira detalles a distancia. Los detalles decorativos no
añaden simulación ni cuerpos dinámicos. El conjunto participa en la caché
compilada de la ciudad. El recuento final con detalles cercanos activados es
de 28 lotes de dibujo, 142 instancias y 4.906 triángulos instanciados. Esto
no equivale a una medición del FPS del juego completo.

La revisión con vuelo detectó fallos que las pruebas anteriores de límites
y serialización no cubrían: paredes orientadas al revés, una piel vertical
separada de su cubierta, medianeras retraídas en ambos lotes y rendijas en
el techo del portal. Se corrigieron localmente en este módulo:

- Copias de polígonos con orientación clockwise antes de extruir; los
  polígonos OSM originales permanecen intactos.
- Paredes coloreadas y tapas en la misma malla cerrada, sin piel flotante.
- Retranqueo selectivo que conserva medianeras y un ala que se recorta
  contra su límite real; la junta entre 397 y 303 pasa de 0,43 m a 0 m.
- Cubierta continua del portal y solape de los volúmenes que se encuentran.
- Friso azul como una única banda con ingletes, sin los cortes de 21–37 cm
  que dejaban las cajas recortadas. Plintos cuadrados y fustes unidos en la
  misma malla, nueve columnas con apoyo vertical de al menos 12 cm y puerta
  del retorno anclada a su pared, sin panel adelantado en el corredor.

La nueva regresión comprueba las mallas reales y sus copias restauradas:
winding, aristas abiertas, tapas y contactos entre los volúmenes. OpenGL
pasó 15.897 comprobaciones y headless 15.869, sin fallos. También se revisaron
siete cámaras idénticas antes/después, incluyendo cubierta, posterior y bajo
el portal. Los cuatro tanques altos, el toldo contenido y el paso cubierto
libre de 1,2 × 0,9 m siguen validados. Se mantienen nueve soportes cilíndricos
con colisión y las colisiones de los volúmenes estructurales. Registros:
`tejas-opposite-unit-assembly.log`, `tejas-opposite-unit-assembly-gl.log` y
`C:\mycity-review\city-fly-review\tejas-volume-final.log`.

## Revisar en una copia QA

El lanzador reutilizable prepara una copia de la ciudad y abre el vuelo libre:

```powershell
& 'C:\mycity\tools\start_city_review.ps1'
& 'C:\mycity\tools\start_city_review.ps1' -PortalDetail
```

Usa `C:\mycity-review\city-fly-review` y el perfil independiente
`MyCityReview/CityFlyReview`. Copia únicamente geometría editada, objetos y
GPS desde `MyCityReview/AirportPlaythrough`; `-SourceProfilePath` permite
elegir otro perfil. No copia adaptación ni progreso de misiones. `-PrepareOnly`
prepara sin abrir la ventana, incluso si Godot está activo. Para lanzar la
vista hay que cerrar la ventana actual de Godot; el script no la cierra.
`-Benchmark` ejecuta la medición con cámara fija.

La vista previa monta la ciudad real sin misiones. Su cámara inicial está
en `(-408, 2.5, 410)`, con un campo de visión de 50°.

- **WASD:** desplazarse según la dirección de la mirada. **Espacio/E:** subir;
  **Ctrl/Q:** bajar.
- Mantener **botón derecho:** girar la cámara. Soltarlo devuelve el cursor.
  **Esc:** libera primero el puntero si estaba capturado; en otro caso sale.
- **Shift:** velocidad ×4; **Alt:** velocidad ×0,25. La **rueda** ajusta la
  velocidad entre 2 y 120 m/s, partiendo de 8 m/s.
- **1–3:** volver a las vistas fijas de Tejas. **4:** detalle del portal desde
  el ángulo del reporte fotográfico. Al perder el foco de la ventana
  se libera el cursor y se pausa el movimiento.

La vista interactiva está limitada a 60 FPS. Para ejecutar directamente en
otra copia QA preparada con scripts actuales y perfil propio:

```powershell
$qaProject = 'C:\mycity-review\carlos-care-validation'
& C:\Godot\godot.exe --path $qaProject --script res://tests/tejas_opposite_preview.gd -- --monte-architecture-test
```

`--capture-once` guarda
`user://tejas_opposite_view.png` y termina. `--benchmark` activa la medición
de la cámara fija; `--keep-open` conserva la ventana al acabar.

Comprobación geométrica y de serialización asociada:

```powershell
& C:\Godot\godot.exe --headless --path $qaProject --script res://tests/tejas_opposite_facade_test.gd -- --monte-architecture-test
& C:\Godot\godot.exe --path $qaProject --rendering-method gl_compatibility --script res://tests/tejas_opposite_facade_test.gd -- --monte-architecture-test
```

Esa prueba revisa identidad, geometría finita, límites de la huella, espacio
peatonal del portal, detalles agrupados y restauración desde caché. La escena
`game/tests/tejas_opposite_showcase.gd` permite inspeccionar solo el conjunto;
`tejas_opposite_location_probe.gd` documenta la ubicación y las caras OSM.
