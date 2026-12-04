# Base arquitectónica sólida — estudio separado

Abrir `monte_matadero_construccion_solida.blend` para editar las piezas. La colección `CONSTRUCCION_SOLIDA_EDITABLE` contiene los edificios y la calle. Tecla **0 del teclado numérico**: cámara de revisión. Cada pieza de construcción tiene su propia malla editable; los materiales se comparten.

`monte_matadero_construccion_solida.glb` contiene únicamente tres mallas estáticas: edificio azul, edificio claro y calle/aceras. Tiene 13.260 triángulos y materiales opacos sencillos. No incluye las mallas fragmentadas originales ni cámaras.

Los muros, losas, cubierta, marcos, columnas y barandillas son piezas cerradas con volumen. Se comprobaron **0 bordes abiertos y 0 bordes no manifold** en las piezas de construcción antes de exportar. Son elementos ensamblados, con intersecciones de construcción, no una única unión booleana. Los portales conservan un paso abierto bajo su techo; las puertas y ventanas tienen carpintería cerrada.

## Alcance y referencia

Es una **base nueva aproximada según la imagen de ejemplo**, no una reparación automática de la geometría del GLB ni una reproducción exacta de todas sus fachadas. Longitudes, profundidades, alturas y zonas ocultas son valores de diseño. Colores y materiales son básicos; no se han transferido las fotografías ni los colores de vértice de la referencia a la nueva construcción.

El GLB original permanece intacto en Descargas. Una copia importada está en la colección oculta `REFERENCIA_ORIGINAL_OCULTA_NO_ALINEADA` del archivo Blender, con sus transformaciones y colores. Su escala y orientación no se han registrado métricamente con el estudio nuevo. Revelar esa colección sirve para estudiar los fragmentos, no para hacer una superposición exacta.

Este estudio **no modifica el mapa, el generador ni los edificios de MyCity**. La calzada de 12,8 m y edificios de 11,2 / 8,2 m son parámetros editables del estudio. La ubicación en el juego requiere alinear cada edificio a sus parcelas reales antes de integrarlo.

La fuente contiene 686.026 triángulos repartidos en cinco mallas abiertas; se conservaron como referencia. `validacion.json` guarda el hash del archivo fuente y las comprobaciones de la construcción. El generador reproducible es `tools/build_monte_matadero_solid.py`.
