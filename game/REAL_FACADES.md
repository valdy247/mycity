# Fachadas reales: tanda 1

- Iglesia del Pilar: way 437450994, Estévez 151, referencia fotográfica del usuario; iglesia blanca, techo inclinado, torre con dos arcos por lado, cúpula y cruz. https://mapcarta.com/W437450994 ; https://arquidiocesisdelahabana.org/parroquias/
- Policlínico Abel Santamaría: Monte entre Romay y Fernandina. Foto del usuario; fachada azul con bandas caladas. https://fotosdlahabana.com/clinica-san-juan-bosco-calle-monte-habana-cuba/ . Requiere huella o nodo sanitario identificado en el OSM local. No se asigna una casa arbitraria.
- Cristina: way 194910494, pórtico clásico y arcos. https://www.cibercuba.com/noticias/2019-11-12-u199370-e199370-s27315-restauran-estacion-cristina-museo-ferrocarril-cuba
- La Dependiente: way 290017021, referencia de pabellones históricos de mampostería y ventanas arqueadas. https://www.cibercuba.com/noticias/2025-10-22-u1-e208574-s27061-nid313393-controlado-incendio-hospital-dependiente-habana . Fachada aproximada, no reconstrucción del recinto hospitalario entero.
- Torres de Tejas: Tejas 1 way 320464758 y Tejas 2 por nombre exacto. https://mapcarta.com/W320464758 ; https://www.martinoticias.com/a/cuba-edificios-esquina-tejas-deplorable-estado/122795.html . Usa plantas OSM si disponibles (20 para Tejas 1 según directorio), si no, referencia de 22. 

## Cafetería Esquina de Tejas: referencia fotográfica

La cafetería corresponde exclusivamente a **way 360422640**, en la esquina de
Calzada del Cerro y Calzada del 10 de Octubre. No sustituye las torres de Tejas.
Se usaron las dos fotografías aportadas por el usuario; proporciones, colores y
altura de 9,4 m son estimaciones visuales, no mediciones topográficas.

- Esquina redondeada hacia dentro, radio de 2 m y ocho segmentos; se conserva la huella OSM original.
- Pórticos en ambos frentes, de 2,35 m de profundidad y 4,5 m de altura libre.
- Columnas azules redondas con plintos cuadrados, balaustres blancos torneados,
  arcos verdes con relieve, contraventanas rojizas y rótulos de la cafetería.
- Mallas compartidas agrupadas por zona y material; balaustres finos visibles
  hasta 100 m. Sin nodos, animaciones ni colisiones por adorno.
- Se verifican las bases y colisiones de los pilares dentro de la huella segura,
  un paso de 0,9 m con radio de jugador de 0,28 m y la caché compilada.

Vista previa (1: esquina; 2: Cerro; 3: Diez de Octubre):

```powershell
godot --path C:\mycity\game --script res://tests/tejas_preview.gd -- --monte-architecture-test
```

Pruebas de geometría, mallas y colisiones:

```powershell
godot --headless --path C:\mycity\game --script res://tests/tejas_facade_test.gd
```

El mostrador es una representación exterior; no se añadió un negocio jugable ni
un interior de misión. La casa, La Alborada y los otros monumentos se conservan.

Comparación estática en Intel UHD, 960 × 600, misma cámara, 5 s de calentamiento
y 240 fotogramas, sin capturas durante la medición: media anterior 8,71 ms,
nueva 8,26 ms; llamadas de dibujo 1090 → 1098, primitivas 263652 → 274640.
Los tiempos varían entre ejecuciones y no equivalen a los FPS de una partida
con personajes. Registros: `tejas-controlled-before.log`,
`tejas-controlled-after.log` y `tejas-render-test.log`.

No se incorporan fotografías como texturas. La geometría usa lotes y mallas agrupadas del juego. Se preservan los cambios manuales, el relieve plano, el renderer y la resolución. Los interiores y la comprobación visual de Godot quedan pendientes.
