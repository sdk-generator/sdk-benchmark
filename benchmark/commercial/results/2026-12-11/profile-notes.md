# PokeAPI y Casafari, evidencia del perfil Xdebug

Los perfiles se recogieron con Xdebug 3.5.0, PHP 8.4.28 y transporte simulado. Cada archivo se procesó en streaming. Las aristas cuentan llamadas a cada función desde su llamador. El coste propio excluye los descendientes. Las cifras inclusivas de aristas anidadas se solapan y se informan por separado. Los tiempos pertenecen al perfil instrumentado, con 131 peticiones por variante en PokeAPI y 281 por variante en Casafari.

## Casafari, lista de tipos

- Por respuesta, el JSON contiene 20 listas `names` de cinco strings y 40 listas `countries` de tres. Se mantienen 60 `array_all` y 220 callbacks escalares por respuesta en los dos lados.
- Con el generador publicado, cada una de esas listas se comprobaba en el DTO y se pasaba a un constructor de la colección del runtime. Su ruta de respuesta invocaba directamente `ArrayObject::__construct` tras detectar el contexto, como muestra `sdk-runtime:v2.1.0:src/TypedArray.php`.
- El candidato alcanza `Hydrator::scalars` 16.860 veces, 60 por respuesta. Ese método repite el mismo chequeo de forma y tipo, consulta el contexto y usa `TypedArray::trusted`. Hay 17.706 invocaciones candidate de `trusted`, con las mismas invocaciones a `ReflectionClass::newInstanceWithoutConstructor` y `storeUnchecked`. De ellas, 16.860 vienen de `scalars` y 846 del fallback de colecciones, tres por respuesta más tres creaciones iniciales para resolver metadatos de tipos. La variante publicada tenía 17.706 invocaciones a su constructor del runtime.
- En la muestra instrumentada el coste propio de `scalars`, `trusted` y `storeUnchecked` fue 426, 158 y 35 µs por respuesta, respectivamente. El constructor sustituido tenía un coste propio de 81 µs por respuesta. En ambas variantes se ejecutaron dos búsquedas de propiedades del DTO por respuesta. El total del perfil pasa de 3,46 a 3,83 ms por petición. La ruta escalar es un candidato para un experimento controlado. La prueba sin instrumentación mide la diferencia global, +10,6 %, con otros cambios presentes.

La forma de la rama generada está confirmada en `WithCountriesDTO.php:25` de la regeneración previa, y en las aristas de ese DTO a `Hydrator::scalars` del perfil exacto:

```php
'countries' => ($list = Hydrator::scalars($value, StringArray::class, 'string')) !== null
    ? $this->countries = $list
    : parent::assignMember($name, $value),
```

La ruta de `names` es equivalente. Fuentes: `PhpContractEmitter::inlineMemberArm` y `Hydrator::scalars` del candidato.

## PokeAPI, un Pokémon

- Cada respuesta construye 3.984 DTO en ambas variantes. El helper `Hydrator::models` se ejecuta 125 veces y construye directamente 1.394 objetos por respuesta. El JSON contiene 110 moves y 1.189 entradas `moves[*].version_group_details`. En el perfil exacto, `Move::assignMember` llama 110 veces a `Hydrator::models` y 110 veces al constructor de la colección.
- Las 16.375 llamadas a constructores de colecciones del candidato, 125 por respuesta, ejecutan `TypedArray::checkTypes`. En el publicado, sus 16.375 equivalentes se resolvían con el constructor tolerante del runtime. En esta ruta hay cero `trusted` y cero `scalars`. Coste inclusivo observado del constructor de colección 279 → 1.364 µs por respuesta, en el perfil instrumentado. La validación añadida es una hipótesis para el diferencial sin perfil.
- El fallback miembro a miembro ejecuta `Model::assignMember` 2.589 veces por respuesta en el publicado y `DTO::assignMember` seguido de `Wire::property` 2.587 veces en el candidato. Los miembros `move_learn_method` y `version_group` de `MoveVersionGroup` explican 2.378 llamadas por respuesta. El coste propio agregado del nuevo `assignMember` y `Wire::property` es 8,44 ms por respuesta frente a 5,64 ms para el método publicado, con `property_exists` como hijo en ambos perfiles. El fallback es una segunda hipótesis para evaluar independientemente de las colecciones.
- El total instrumentado va de 105,07 a 101,23 ms por respuesta, aunque la prueba sin Xdebug mide +5,9 % en la mediana. En el perfil candidato también baja el coste de varios componentes compartidos. El perfil permite identificar rutas y contar trabajo adicional. Para atribuir la regresión sin perfil hay que cambiar una ruta cada vez y reejecutar la comparación.

El brazo de modelo de `PhpContractEmitter::inlineMemberArm` genera `new Coleccion(Hydrator::models(...))` para `version_group_details` en ambos generadores. El runtime publicado recibía esa llamada en su wrapper de respuesta tolerante y el candidato la recibe en el constructor que comprueba el tipo.
