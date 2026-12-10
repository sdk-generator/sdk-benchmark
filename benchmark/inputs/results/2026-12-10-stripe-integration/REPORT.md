# Stripe: ramas integradas frente a las versiones publicadas

Ejecuté el benchmark de Stripe que conserva el proyecto y añadí una segunda operación que construye parámetros de consulta e hidrata una colección de 50 clientes. Generé los tres SDK desde el mismo contrato de Stripe v0.4.0, verificado por SHA-256. A usa generador/runtime v2.0.0, B usa los publicados v3.0.0/v2.1.0 y C usa los tres commits de integración. A y B usan typed-array 1.4.1. C instaló los commits locales con alias de Composer. Las otras 12 dependencias de ejecución coincidieron en versión y referencia. [Revisiones y contrato](revisiones.json)

Dos series de 60 bloques por operación, tres variantes y dos modos de OPcache produjeron **1.440 procesos PHP nuevos**. El orden se intercaló, con un CPU lógico y sin red en Docker. Los preflight comprobaron la misma solicitud PSR-7 y los mismos datos hidratados en las tres variantes. Cada proceso mide la primera llamada, la segunda y 100 posteriores. Los intervalos del 95 % salen de 20.000 remuestreos por bloques.

| Escenario | Publicado B, series 1 / 2 | Integrado C, series 1 / 2 | Cambio C frente a B |
| --- | ---: | ---: | --- |
| Un cliente, primera llamada sin OPcache | 3,584 / 3,513 ms | 3,497 / 3,429 ms | −2,4 % en ambas series. IC [−5,4 %, −0,0 %] y [−4,1 %, −1,0 %]. |
| Un cliente, primera llamada con caché de ficheros | 1,355 / 1,333 ms | 1,367 / 1,299 ms | +0,9 % y −2,5 %. El signo cambió entre series. |
| 50 clientes, primera llamada sin OPcache | 4,053 / 3,962 ms | 4,065 / 3,928 ms | +0,3 % y −0,9 %. Ambos intervalos incluyen cero. |
| 50 clientes, llamadas posteriores sin OPcache | 147,3 / 145,5 µs | 159,7 / 155,9 µs | **+8,4 % y +7,2 %**. IC [+4,7 %, +11,4 %] y [+5,0 %, +9,7 %]. |
| 50 clientes, llamadas posteriores con caché de ficheros | 140,7 / 139,1 µs | 149,9 / 146,8 µs | **+6,5 % y +5,6 %**. IC [+4,5 %, +9,1 %] y [+3,9 %, +7,4 %]. |
| PHP generado | 13.564 archivos y 13.807.454 bytes | 7.805 archivos y 11.247.431 bytes | **−42,5 % de archivos y −18,5 % de bytes**. |

La regresión con 50 clientes se repitió en ambos modos de caché. El tiempo total desde el lanzamiento hasta el primer resultado de esa operación tuvo intervalos que incluyeron cero en las cuatro comparaciones C frente a B. El experimento cuantifica el efecto de la integración completa en esas operaciones. La contribución de cada cambio al coste de las listas queda pendiente de perfilado. [Un cliente, serie 1](series-1/SUMMARY.md) · [Un cliente, serie 2](series-2/SUMMARY.md) · [50 clientes, serie 1](list/series-1/SUMMARY.md) · [50 clientes, serie 2](list/series-2/SUMMARY.md)

[Reproducción](../../stripe-integration/README.md).

## Repetición desde el repositorio separado

La receta reconstruyó las tres instalaciones con los lockfiles conservados y confirmó el mismo número de archivos y bytes generados. Los commits públicos de las ramas candidatas tienen el mismo contenido ejecutable que los merges locales. Se repitieron ambos escenarios con 1.440 procesos nuevos y el mismo preflight.

| Métrica de C frente a B | Serie 1 | Serie 2 |
| --- | ---: | ---: |
| Un cliente, primera llamada sin OPcache | −2,8 % [−3,6 %, −2,3 %] | −2,8 % [−3,6 %, −1,5 %] |
| 50 clientes, llamadas posteriores sin OPcache | +8,3 % [+5,6 %, +10,0 %] | +4,9 % [+3,3 %, +7,6 %] |
| 50 clientes, llamadas posteriores con caché de ficheros | +8,4 % [+6,6 %, +9,7 %] | +5,3 % [+3,7 %, +7,1 %] |

Para la lista, esto equivale a unos 7–12 microsegundos adicionales por llamada en la repetición. La primera llamada de ese escenario y el tiempo total hasta el primer resultado tuvieron intervalos que incluyeron cero en todas las comparaciones C frente a B. Los tiempos se refieren a ejecución local con transporte simulado.

[Un cliente, serie 1](replay/single/series-1/SUMMARY.md) · [Un cliente, serie 2](replay/single/series-2/SUMMARY.md) · [Lista de 50, serie 1](replay/list/series-1/SUMMARY.md) · [Lista de 50, serie 2](replay/list/series-2/SUMMARY.md) · [Revisiones](replay/revisions.txt)
