# La Alborada y fachadas contiguas

Reconstrucción procedural a partir de la fotografía aportada en esta conversación.
Las proporciones y colores son aproximaciones visuales; las huellas proceden del
OSM local. Las alturas medidas de OSM, si existen, prevalecen sobre la estimación.

Mirando la casa desde la calle, el orden hacia la derecha es:

| Huella OSM | Perfil | Frente seguro |
| --- | --- | ---: |
| 578108833 | La Alborada: amarillo, azul, persianas en dos niveles y claraboya corrida | 11,152 m |
| 578108832 | Colonial celeste, pórtico rectangular y balcón continuo | 12,295 m |
| 578108831 | Colonial crema, puertas altas y relieves | 9,997 m |
| 578108830 | Continuación ocre con balcón y cornisa | 18,969 m |

Los frentes se aplanan retranqueando una pequeña parte de las huellas **ya
recortadas**, sin recuperar superficie sobre las aceras. La auditoría verifica
que el área añadida y el solapamiento con calzada/aceras sean cero, y muestrea
una banda peatonal libre de 0,9 m detrás de los pilares.

La casa 578108825 mantiene sus funciones, frente de 5,8367 m, altura y puerta.
Las ediciones guardadas del jugador se respetan. No se modifican guardados,
controles, misiones ni señalización.

## Ejecutar

Ciudad jugable con el mismo modo de fachadas personalizadas:

```powershell
godot --path C:\mycity\game res://main.tscn -- --monte-architecture-test
```

Vista previa sin personajes ni misiones:

```powershell
godot --path C:\mycity\game --script res://tests/photo_neighbors_preview.gd -- --monte-architecture-test
```

Teclas 1–5: casa y cuatro vecinos. Tecla 6: vista del conjunto desde la calle.
El arranque normal del proyecto sigue siendo el aeropuerto.

Auditoría geométrica:

```powershell
godot --headless --path C:\mycity\game --script res://tests/photo_neighbors_audit.gd -- --monte-architecture-test
```

## Rendimiento y comprobaciones

Se reutilizan materiales, textura de revoco existente, MultiMesh por zona y
material, malla compartida para relieves y el sistema de detalle por distancia.
Las molduras y barandillas no añaden cuerpos físicos ni nodos por pieza.

Comparación con una sola instancia, Intel UHD, 960 × 600, cámara fija,
sin VSync, 5 s de calentamiento y 240 fotogramas por versión:

| Medida | Antes | Después |
| --- | ---: | ---: |
| Tiempo medio | 20,69 ms | 21,46 ms |
| Percentil 95 | 29,67 ms | 30,50 ms |
| Llamadas de dibujo | 3356 | 3360 |
| Primitivas | 1017336 | 1019426 |

Es una vista estática de la ciudad, sin el coste de los personajes o misiones.
Otras ejecuciones mostraron variación de tiempos; no representa una garantía de
FPS de toda la partida. El aumento geométrico medido es del 0,21 %.

Registros: `photo-controlled-before.log`, `photo-controlled-after.log`,
`audit-photo-new.log`. Se verificó también la restauración de la caché compilada
en `photo-cache-restore-audit.log`. Para repetir la comparación con un respaldo,
la vista previa admite `--benchmark --baseline-script=C:/ruta/cuba_world.gd`.

Respaldo previo a esta reconstrucción:
`C:\mycity-backups\alborada-photo-20261130-004225`.


## Restauraci?n de la integraci?n ? 4 de diciembre de 2026

La integraci?n `85286b9` conserv? una versi?n antigua de los vecinos: despu?s
del recorte de las aceras, eleg?a un tramo corto del frente. La Alborada se
decoraba en solo 4,412 m y el vecino celeste en 5,287 m, dejando grandes paredes
vac?as. Se recuperaron los perfiles y el retranqueo seguro del respaldo local
`61036ae`, junto con sus persianas, balcones, carpinter?as y relieves. Las
alturas de referencia solo sustituyen estimaciones; los datos expl?citos de
OSM y las ediciones del jugador mantienen prioridad.

Se comprob? con el mapa real:

| Edificio | Antes | Frente restaurado | ?rea a?adida fuera de la huella recortada | Solapamiento con calle/acera protegida |
| --- | ---: | ---: | ---: | ---: |
| La Alborada | 4,412 m | 11,152 m | 0 m? | 0 m? |
| Colonial celeste | 5,287 m | 12,295 m | 0 m? | 0 m? |
| Colonial crema | 9,794 m | 9,997 m | 0 m? | 0 m? |
| Continuaci?n ocre | 18,969 m | 18,969 m | 0 m? | 0 m? |

Pasaron ocho pruebas: `photo_neighbors`, `compiled_buildings`,
`city_palette_batch`, `havana_frontages`, `real_facades`, `gps_coordinates`,
`recovery_integration` y `home_return`. El nuevo `photo_neighbors_test.gd`
incorpora la auditor?a del mapa a la selecci?n habitual de archivos
`*_test.gd`; antes solo exist?a como auditor?a manual. Incluye la preservaci?n
de una huella editada por el jugador.

`photo_buildings_review.gd` dibuj? las cinco fachadas con Godot GL Compatibility
a 1280 ? 720, comparando antes/despu?s con la misma c?mara e iluminaci?n.
Es una vista aislada de la fila, sin cargar el resto de la ciudad. Comprob?
que las mallas generadas usaran el contorno corregido, que el frente de la
casa siguiera midiendo 5,8367 m y que las 36 consultas f?sicas con una c?psula
de 1,6 m de alto y 0,28 m de radio pasaran libres por los cuatro portales.
La auditor?a geom?trica tambi?n muestre? la banda libre de 0,9 m.

Las capturas y los registros locales est?n en
`C:\mycity\recovery_20261204\building_review_evidence`; la lista de resultados
est? en `C:\mycity\recovery_20261204\building_tests_results.json`. Se us? el
perfil separado `MyCityReview/BuildingReview`, sin escribir en la partida.
Esta correcci?n conserva el agrupamiento de materiales y geometr?a existente.
No se volvi? a medir el rendimiento de toda la ciudad. La fidelidad sigue
siendo una aproximaci?n procedural de las referencias, no una reconstrucci?n
medida de todos los edificios.
