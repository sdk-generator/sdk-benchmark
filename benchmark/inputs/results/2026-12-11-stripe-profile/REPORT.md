# Perfilado de Stripe, lista de 50 clientes

11 de diciembre de 2026

Se reprodujo la regresión del SDK candidato frente a sdk-generator 3.0.0, sdk-runtime 2.1.0 y typed-array 1.4.1. Las variantes candidata y corregida usan la misma revisión de typed-array, 78b2122. El contrato de Stripe y las dependencias de ejecución se fijaron con los lockfiles del [benchmark del 10 de diciembre](../2026-12-10-stripe-integration/REPORT.md).

## Origen del trabajo duplicado

El PR #63 llevó a Model el despacho de los campos cuando introdujo esa clase base. El commit 48a7f4c, que pretendía separar Model y DTO, dejó la asignación en Model y antepuso otra búsqueda en DTO. La fusión local coincide byte a byte con la rama candidata en src/. [PR #63](https://github.com/sdk-generator/sdk-runtime/pull/63) · [Commit de separación](https://github.com/sdk-generator/sdk-runtime/commit/48a7f4c5dbfc583c3305cca297fad5c37fc770d6)

~~~php
// DTO miraba si el campo estaba declarado.
if ($this->propertyFor($name) !== null) {
    parent::assignMember($name, $value);
}

// El padre buscaba de nuevo la propiedad para hacer la asignación.
$property = $this->propertyFor($name);
$this->{$property} = Hydrator::hydrateProperty($this, $property, $value, $where);
~~~

El perfil de Xdebug registra 40.200 llamadas a propertyFor() en 402 peticiones de 50 clientes, dos búsquedas de metadata por cliente. En la variante publicada había una búsqueda por campo. La decodificación e hidratación de la respuesta concentró el coste. [Resumen del perfil original](xdebug-resumen.txt)

El constructor de CustomerArray también comprobaba el tipo de cada cliente ya construido. La variante experimental que evitaba ese trabajo dio −1,1 µs por llamada frente al candidato, con un intervalo del 95 % de −3,4 a +3,8 µs. El parche conserva las comprobaciones de typed-array.

Un ensayo separado con 30 bloques comparó los cambios como prototipos. Resolver una vez el campo recuperó 5,4 µs por llamada (IC 95 % de 1,9 a 10,1 µs). Construir metadata con el constructor de su mapa tipado evitó el despacho genérico e hizo la llamada 26,1 µs más corta respecto al candidato (IC 95 % de 21,9 a 30,2 µs). Estas diferencias se estiman con las medianas de cada variante y no se suman. [Muestras del ensayo](ablacion.jsonl)

## Responsabilidades del parche

- Model contiene campos tipados y validación. La hidratación por JSON solo acepta DTO entre los descendientes de Model.
- DTO es el único propietario de assignMember() en el runtime. Resuelve la propiedad una vez y usa el hidratador para convertir el valor. El resultado pasa por la misma propiedad y su regla. Los campos adicionales los sigue gestionando DTO.
- FormBody hereda de Model directamente. Su constructor asigna valores PHP del tipo declarado y valida el conjunto. Una llamada que antes pasaba un array a una propiedad de colección debe construir primero la colección. Lo mismo vale para valores de enum y DTO anidados.

~~~php
// FormBody recibe valores preparados por quien lo llama.
$form = new Post(
    name: 'Ada',
    ids: new IntegerMinimum1Array([1, 2]),
);

// DTO es quien puede tomar un objeto decodificado.
$customer = new Customer((object) ['metadata' => (object) ['source' => 'web']]);
~~~

El generador emite para metadata un camino directo que invoca el mismo constructor que elegía la ruta genérica cuando el valor es un objeto JSON. Las demás formas pasan por el despacho general de DTO.

~~~php
'metadata' => $value instanceof \stdClass
    ? $this->metadata = new MetadataMap($value)
    : parent::assignMember($name, $value),
~~~

## Confirmación con el SDK regenerado

| Lista de 50, llamadas repetidas | Publicado | Candidato | Corregido | Corregido frente a publicado |
| --- | ---: | ---: | ---: | ---: |
| Sin OPcache, serie 1 | 152,9 µs | 164,9 µs | 138,8 µs | −9,2 % [−11,7 %, −6,5 %] |
| Sin OPcache, serie 2 | 156,9 µs | 168,1 µs | 139,8 µs | −10,9 % [−13,5 %, −6,6 %] |
| Caché de archivos, serie 1 | 144,7 µs | 156,6 µs | 132,2 µs | −8,6 % [−11,6 %, −5,0 %] |
| Caché de archivos, serie 2 | 148,7 µs | 154,4 µs | 135,9 µs | −8,6 % [−11,2 %, −5,9 %] |

El SDK regenerado recuperó la pérdida y quedó entre un 8,6 % y un 10,9 % por debajo de la latencia publicada de la lista. Frente al candidato original redujo el tiempo entre un 12,0 % y un 16,8 %. Todos los intervalos emparejados de esa métrica quedaron por debajo de cero. El perfil del SDK corregido observó la construcción de CustomerArray, con sus comprobaciones, y cero búsquedas genéricas de propiedades para metadata. Los resultados de la primera llamada y de un solo cliente quedan en las series enlazadas abajo.

## Evidencia y pruebas

La variante A de los datos es la publicada, B es el candidato original y C es el corregido. Se ejecutaron 1.440 procesos PHP nuevos, con 60 bloques emparejados por serie y dos series por escenario. El transporte Guzzle simulado recibió la misma solicitud y los resultados incluyeron los mismos campos, incluido metadata en la lista. Cada proceso mide una primera llamada, una segunda y 100 posteriores. Las cifras de rendimiento se tomaron sin Xdebug. La preparación, las pruebas y el perfilado se ejecutaron fuera de esa medición.

- [Lista de 50, serie 1](list/series-1/SUMMARY.md) y [serie 2](list/series-2/SUMMARY.md).
- [Un cliente, serie 1](single/series-1/SUMMARY.md) y [serie 2](single/series-2/SUMMARY.md).
- Runtime: PHPStan, 762 pruebas y 2.757 aserciones; verificación de API y pruebas HTTP y de streaming..
- Generador y SDKs de prueba: 840 pruebas y 4.618 aserciones; 50 contratos generados, analizados e instalados y 28 comprobaciones de humo..

[Huellas SHA-256 de los archivos fuente medidos](fuentes.sha256).
