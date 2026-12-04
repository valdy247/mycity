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
