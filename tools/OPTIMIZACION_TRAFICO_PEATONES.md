# Tráfico y peatones: optimización verificada

30 de noviembre de 2026. Godot 4.7.2, GL Compatibility, Intel UHD.

Se eliminaron búsquedas globales repetidas y asignaciones de formas físicas.
Se conservan rutas, frecuencias de actualización, colisiones, población y
recursos visuales. No se cambiaron economía ni etapas de la historia.

## Comparación con el mapa real

Prueba aislada de componentes con las calles y colisiones reales: 3.166 tramos,
23.679 puntos de navegación, 3.530 destinos y 25.161 puertas. En ambas versiones:
25 vehículos ambientales, cuatro taxis, dos guaguas y 30 peatones más seis
locales. El número de vehículos y peatones que se desplazaron coincidió en
cada muestra. Se ejecutaron secuencialmente, con física a 60 Hz y 720 ticks
medidos por vista (12 segundos).

Los valores p95 son el tiempo por debajo del cual queda el 95 % de las muestras;
un valor menor indica menos trabajo en los fotogramas costosos.

| Medición p95 | Antes | Después |
| --- | ---: | ---: |
| Tráfico, frente a casa | 21,529 ms | 5,176 ms |
| Peatones, frente a casa | 4,834 ms | 3,106 ms |
| Fotograma, frente a casa | 31,705 ms | 18,982 ms |
| Tráfico, MIPYME | 20,975 ms | 5,255 ms |
| Peatones, MIPYME | 6,159 ms | 3,811 ms |
| Fotograma, MIPYME | 26,605 ms | 17,472 ms |

En los 12 segundos frente a casa, los fotogramas de más de 33 ms pasaron de
29 a 2; en MIPYME, de 37 a 2. En MIPYME coincidieron también las 1.346 llamadas
de dibujo y las 365.073 primitivas contabilizadas por el motor.
La preparación gradual de los basureros llevaba dos trabajos menos de avance
en el candidato: 238/672 frente a 240/672 en casa; 388 frente a 390 en MIPYME.
La cantidad final de trabajos es la misma.

Una tercera muestra, con la cámara a la altura usada por interiores, mantuvo
la simulación exterior: tráfico p95 21,521 → 5,886 ms. Los peatones ya estaban
inactivos por la lógica existente. No se construyó la vivienda y esa muestra
no representa el rendimiento dentro de la casa del juego completo.

## Cambios

- `monte_pedestrians.gd`: índice espacial de destinos para buscar rutas y
  poblar calles. Conserva candidatos, orden, decisiones aleatorias y comprobaciones
  originales. En el fixture de 4.096 destinos, las filas examinadas bajaron de
  491.520 a 108.080 y las 60 rutas seleccionadas coincidieron exactamente.
- `cuba_world.gd`: revisión explícita de puertas. Registrar una puerta o
  reemplazar el array invalida el índice. Una futura edición de un diccionario
  existente debe llamar a `invalidate_npc_doorways()`.
- `monte_services.gd`: validación por revisión en tiempo constante; conserva
  validación profunda para datos antiguos sin revisión. Construye y libera el
  índice entre varios ticks, publicándolo solamente al estar completo. La
  limpieza de bolsas mantiene su cadencia durante la preparación.
- `monte_services.gd` y `traffic_bypass.gd`: reutilizan las formas de dimensiones
  fijas. Cada consulta sigue comprobando el mundo actual con sus transformaciones,
  máscaras, exclusiones y movimiento; no se almacenan resultados de colisiones.

En el mapa real, la comparación reiterada de puertas consumía aproximadamente
17–22 ms por lote de dos basureros. Después, las comprobaciones de revisión
registraron unos 0,006 ms por lote. Preparar las 25.161 puertas tomó 22,946 ms
de trabajo total repartido en 20 tramos, con máximo registrado de 1,216 ms.
El presupuesto es orientativo y puede sobrepasarse por planificación del sistema.

## Verificación

Pasaron once pruebas diferentes: edificios compilados, destinos peatonales,
consulta espacial de destinos, construcción peatonal distribuida, rutas de taxi,
estacionamiento de taxi, semáforos, geometría de calles, puertas de esquinas,
sensores de tráfico y rendimiento/invalidación de servicios.

Se comprobaron también ediciones de puertas del mismo tamaño, cambio de mundo,
cambio de revisión durante una construcción parcial, limpieza de bolsas mientras
se prepara el índice y 1.200 consultas físicas equivalentes con obstáculos
movidos, rotaciones y las capas de colisión existentes.

Los 32 archivos originales respaldados conservan sus hashes. El checkpoint de
la partida de revisión también permanece idéntico. Las pruebas no iniciaron ni
reiniciaron la partida del usuario.

## Alcance y reproducción

La comparación usa mundo, vehículos y peatones reales, con un controlador de
prueba que excluye historia, comercio e interiores. Sus FPS no deben presentarse
como FPS garantizados de la partida completa. Las cargas frías y calientes no
se comparan como si fueran una mejora del código.

Para mantener condiciones comparables, el protocolo prepara primero la red con
obstáculos inmóviles, restablece reloj y semilla, calienta 18 segundos y mide
ticks físicos iguales. Esa preparación no reproduce el arranque en vivo.

Fixture: `game/tests/city_simulation_benchmark.gd`. Solo permite el perfil
`MyCityReview/TrafficPerformance`. Se ejecutó con las copias independientes
`C:\mycity-review\traffic-baseline` y `C:\mycity-review\traffic-candidate`, una
sola instancia a la vez, proceso Hidden y argumentos:

```text
--script res://tests/city_simulation_benchmark.gd -- --sim-seconds=12 --sim-views=home,mipyme,interior_simulation --monte-architecture-test --review-controls
```

Resultados: `traffic-city-baseline-reproducible.json`,
`traffic-city-candidate-reproducible.json` y sus registros
`traffic-city-baseline-controlled.log` / `traffic-city-candidate-controlled.log`.
La medición anterior con preparación en vivo se conserva por separado en
`traffic-city-baseline.json`; no se mezcló con esta comparación.

El proyecto de revisión cerrado quedó sincronizado para el siguiente arranque.
