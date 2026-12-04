# Carlos: construir y acompañar

## Revisión cinematográfica

La versión actual añade tres colocaciones manuales antes de ofrecer el avance
rápido. La cámara muestra a Carlos desplazándose con un bloque visible y la
pared crece durante el montaje. Un plano cercano representa el bloque que
resbala, el golpe contra un apoyo y la reacción de Carlos. Son animaciones
procedurales sencillas; no se ha añadido captura de movimiento.

El vecino tiene un carro visible con puerta móvil. El jugador acompaña a
Carlos hasta él y activa la ayuda para sentarlo. El vecino conduce en un
recorrido cinematográfico por la red vial del mapa. Hay viaje de regreso a la
obra, en vez de dejar al jugador a casi 800 metros. La llegada busca suelo y
espacio libre para una cápsula antes de colocar al jugador y a Carlos.

Urgencias tiene tres camillas, Carlos acostado, dos pacientes más, iluminación
interior y personal sanitario. La falta de suministros se resuelve mediante
un mercado ficticio del teléfono: compra única de 180 CUP, opción de ayuda del
vecino si falta dinero, entrega y devolución del paquete al personal. No hay
ninguna compra ni conexión con un marketplace real.

La prueba de mundo cubre 27 comprobaciones: tres bloques manuales, montaje,
accidente, acompañamiento, puerta/carro, ambos recorridos, acceso sanitario,
camilla, compra única, pedido, pared, ventana y recompensa única. Genera PNG
de trabajo, accidente, subida al carro, viaje, sala y Carlos en la camilla
en el perfil MyCityReview/Validation/MyCityReview/MissionPreviewBlocks.
Log: carlos-v2-playthrough-final.log; unidad: carlos-v2-unit.log.

Los siguientes párrafos documentan la primera iteración; el taxi de cuatro
segundos y el paquete del almacén quedan sustituidos por la secuencia anterior.

La segunda obra conserva los 97 bloques y los guardados anteriores. Ahora se
prepara mortero en cuatro pasos, se extiende por hilada y se construye en
tandas. Carlos se mueve hacia el trabajo y ayuda pasando material. Al terminar
la sexta hilada se lastima la mano y la construcción se suspende.

El jugador habla con él y organiza un taxi en la escalera. El traslado utiliza
una transición de cuatro segundos hasta el acceso hospitalario registrado en
el mapa. En urgencias hay recepción, personal sanitario, recogida de un
paquete del almacén después de iniciar la atención, observación y salida.
Carlos descansa y el jugador puede regresar a completar pared y ventana.
El acompañamiento mejora la confianza; la obra paga una única vez al terminar.

El episodio y sus diálogos son ficción. La guardia tiene dificultades con
suministros y registro; el personal busca soluciones y la atención no exige
comprar material. El texto no pretende describir protocolos médicos ni afirmar
que la experiencia sea igual en todos los hospitales cubanos.

Cambios visuales: plano frontal enrasado, losa de hormigón sin baldosas,
bloques de dos huecos y juntas de mortero. Dos MultiMesh dibujan los bloques
y juntas; se conservan colisiones estáticas simples, sin cuerpos dinámicos.
El progreso se guarda por hilada, al salir y en hitos del capítulo sanitario.
La enfermera tiene identidad propia (946), separada de Yordi.

Validación: prueba de geometría/ciclo y recorrido en el mundo GL con perfil
independiente de la partida del usuario. El recorrido comprueba suelo de
urgencias, apuntado a suministros y personal, regreso a la azotea, 97 bloques,
ventana y pago único. Logs: carlos-care-unit.log y
carlos-care-playthrough-final.log. No hay comparación nueva de FPS equivalente.

Archivos: game/carlos_rooftop.gd, game/carlos_care.gd,
game/street_person.gd, dos guardas de entrada en game/main.gd y pruebas.
Se inicia/reanuda con tools/start_mission_preview.ps1 -Controls -ClickCapture.
