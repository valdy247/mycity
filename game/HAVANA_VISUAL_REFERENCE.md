# Calzada / Monte — referencia visual V3

Actualización incremental del mapa Godot, no un mapa nuevo. Referencias: fotografías aportadas del 29 nov al 2 dic y video de Calzada Máximo Gómez (grabación 3 dic; revisión de fotogramas a intervalos de 10 s). No se reutilizan fotografías como texturas.

## Colores
Paleta de albedo de fachada, interpretada a partir de las referencias (la iluminación y las sombras impiden recuperar exactamente la pintura original):
- 35% cal, hueso, crema: #d8d3c5 #d2c6ad #c7bba4 #e0d9ca #c8c6bc #d9cdb8 #e2e0d5.
- 20% gris/cemento: #a5a49c #b9b5ab #aaa69c #c1bfb6.
- 15% azul colonial / turquesa lavado: #82a8c7 #8dbbc3 #a8c8d0.
- 10% verde agua y verde claro: #a4bba5 #99c585.
- 10% ocre y arena: #d1b77d #bca16b.
- 10% rosa viejo: #c49c91 #c1a8a0.
Acentos de bases de columnas: #27608b #284e70 #944a3b #8f7553 #557b69 #a67a1e #777770.
Se elimina el patrón de alto contraste del yeso y su normal map, manteniendo pintura mate; piedra y madera reciben menor contraste. Los materiales compartidos también pueden verse más limpios en edificios personalizados, sin alterar sus modelos.

## Arquitectura
Objetivos para edificios ordinarios elegibles de la calzada: 75% columnas con techo, 10% portales especiales techados, 10% derrumbes parciales, 5% portal abierto. No se asignan fachadas planas al azar; una geometría que no admite un recorte seguro puede conservar el contorno original. Distribución realizada se registra en consola. Altura estimada: 7% una planta, 51% dos, 38% tres, 4% cuatro; se conservan alturas y niveles OSM documentados. Los derrumbes pueden reducir la altura visible. Las entrecalles conservan accesos directos. No se añade suelo fuera de las huellas ni se altera el grafo vial. Las propiedades manuales y monumentos no se regeneran.

## Validación
Pruebas sintéticas en game/tests/havana_frontages_test.gd. Ejecutar Godot 4 sobre el mapa local:
godot --headless --path game --script res://tests/havana_frontages_test.gd
Después recorrer ambos lados de Monte/Cerro, verificar accesos y esquinas y revisar el resumen "MyCity fachadas V2". No se han ejecutado pruebas de Godot en el entorno de edición remoto, ni medido proporciones reales en el OSM local. Las modificaciones no publicadas del usuario deben mantenerse separadas de la rama de prueba.
