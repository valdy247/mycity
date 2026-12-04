# Piloto: Monte entre Matadero y Pila

El piloto está integrado en el generador real de MyCity. Reemplaza 29 exteriores genéricos por volúmenes, portales, vanos y balcones interpretados a partir de 12 fotografías de Mapillary. La casa y los cuatro vecinos ya modelados conservan sus generadores y materiales actuales.

## Abrir y recorrer

Desde `C:\mycity`:

```powershell
powershell -NoProfile -File .\tools\start_monte_pila_preview.ps1
```

- **1** Matadero; **2** Estévez; **3** Pila; **4** portal a pie; **5** aérea.
- **WASD** desplaza la cámara; **E/Espacio** sube; **Q/Ctrl** baja.
- Mantener **clic derecho** permite mirar; rueda cambia velocidad; **Shift** acelera.
- **Esc** suelta el ratón o cierra la revisión.

Es una cámara libre para inspección. El proyecto y perfil de revisión están aislados en `C:\mycity-review\monte-pila-review` y `%APPDATA%\MyCityReview\MontePilaReview`. El lanzador copia exclusivamente los archivos de geometría autorizados del perfil de prueba; no copia ni escribe progreso de misiones.

## Qué se conserva

El eje existente mide **258.55 m**, con 17 segmentos y ancho de calzada de **12.8 m**. El OSM local lo denomina Calzada del Cerro; MyCity lo incluye en su corredor de Monte. Matadero, Estévez y Pila conservan sus coordenadas y cruces. Se mantienen las 34 huellas efectivas, incluidos los frentes retirados 8–9 m de la calzada. No se recuperan edificios que el recorte anterior había eliminado por invadir calles.

Los modelos se insertan antes de la extrusión genérica, evitando superponer dos edificios. Los cuerpos y elementos nuevos quedan dentro de su parcela. Las espigas de área casi cero producidas por el recorte se eliminan únicamente de la envolvente renderizada; la huella canónica permanece idéntica. Las cubiertas quedan cerradas y los balcones se omiten cuando no cabe su losa completa.

Se reutilizan los materiales opacos, pequeñas texturas y agrupación espacial del juego. Las fotografías de referencia quedan fuera de `game` y no se cargan durante la partida. El catálogo JSON se incluye explícitamente en el filtro de exportación Web; no se ha regenerado ni publicado una exportación.

## Referencias y precisión

Autor **havana**, Mapillary, **24-09-2016**, CC BY-SA 4.0. Fuentes y atribución en `assets/references/monte-pila-matadero/README.md` y `references.json`.

El catálogo editable es `game/data/monte_pila_matadero_profiles.json`. Las alturas, ritmos y profundidades son estimaciones visuales: 5 perfiles de confianza alta, 15 media y 9 baja; los otros 5 preservan edificios existentes. Los nueve de confianza baja identifican en sus notas las asociaciones y partes ocultas pendientes de confirmar. No es fotogrametría ni un levantamiento métrico de fachadas actuales.

## Verificación

- **622 comprobaciones del módulo, 0 fallos**: selección, geometría, contención, triángulos, materiales opacos y generación única por ID.
- **39 frentes y 964 posiciones de cápsula**, sin bloqueo, tanto en la prueba aislada como en la ciudad completa.
- Comparación anterior/nuevo: ejes y anchos de calles, 34 huellas, alturas y puertas registradas de los cinco edificios conservados, y umbral de la casa idénticos.
- Carga de escena compilada y pruebas existentes de caché compilada, geometría derivada y streaming: PASS.
- Capturas anterior/nuevo desde cinco cámaras idénticas y un plano cenital. Evidencia en `C:\mycity-review\monte-pila-matadero` y en los perfiles de revisión.

Medición orientativa en esta Intel UHD, OpenGL Compatibility, 1000 × 650, cámara fija en Matadero y 180 cuadros sin VSync: **8.21 ms** de media antes y **10.53 ms** con el piloto; p95 **11.66 / 15.27 ms**, **1031 / 1169** llamadas de dibujo. La revisión no incluye personajes ni las misiones activas: estos datos no representan el rendimiento de toda la partida.

Para repetir la validación completa:

```powershell
powershell -NoProfile -File .\tools\start_monte_pila_preview.ps1 -ValidateOnly
```

El registro es `C:\mycity\monte-pila-candidate.log` y el informe se guarda en `%APPDATA%\MyCityReview\MontePilaReview\monte_pila_validation.json`. `-Capture -Benchmark` guarda las seis imágenes y la medición. `-Variant baseline` usa la instantánea previa congelada fuera del proyecto y no revierte los archivos de trabajo.
