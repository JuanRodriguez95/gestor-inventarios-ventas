# Modelo Entidad-Relación: inventario para tienda naturista

Base de datos: **PostgreSQL**. Complementa a [PRD.md](PRD.md). La forma de construir está en [ARQUITECTURA.md](ARQUITECTURA.md).

## 1. Cómo leer este documento

- Cada **entidad** es una tabla; cada **atributo**, una columna.
- **PK** (llave primaria): identifica cada registro. **FK** (llave foránea): apunta a un registro de otra tabla. **UK**: no se puede repetir.
- En las líneas del diagrama, `||` significa "exactamente uno", `o|` "cero o uno" y `o{` "cero o muchos".

## 2. Diagrama

```mermaid
erDiagram
    categoria ||--o{ producto : agrupa
    marca |o--o{ producto : fabrica
    proveedor ||--o{ compra : abastece
    usuario ||--o{ compra : "registra y anula"
    compra ||--|{ detalle_compra : contiene
    producto ||--o{ detalle_compra : "se compra en"
    producto ||--o{ lote : "tiene"
    detalle_compra |o--|| lote : origina
    usuario ||--o{ sesion_caja : "abre y cierra"
    sesion_caja ||--o{ venta : incluye
    usuario ||--o{ venta : "registra y anula"
    venta ||--|{ detalle_venta : contiene
    lote ||--o{ detalle_venta : "se vende en"
    lote ||--o{ movimiento_inventario : registra
    detalle_venta |o--o{ movimiento_inventario : causa
    usuario ||--o{ movimiento_inventario : hace
    categoria_gasto ||--o{ gasto : clasifica
    usuario ||--o{ gasto : "registra y anula"
    sesion_caja ||--o{ movimiento_caja : acumula
    usuario ||--o{ movimiento_caja : hace
    venta |o--o{ movimiento_caja : mueve
    compra |o--o{ movimiento_caja : mueve
    gasto |o--o{ movimiento_caja : mueve
    usuario ||--o{ historial_cambio : hace
    usuario ||--o{ operacion_procesada : envia

    usuario {
        bigint id PK
        text nombre
        text nombre_usuario UK
        text contrasena_hash
        text rol
        boolean activo
    }
    categoria {
        bigint id PK
        text nombre UK
    }
    marca {
        bigint id PK
        text nombre UK
    }
    producto {
        bigint id PK
        bigint categoria_id FK
        bigint marca_id FK "opcional"
        text nombre
        text descripcion "opcional"
        text presentacion
        text codigo_barras UK "opcional"
        numeric precio_venta
        numeric tarifa_iva
        integer stock_minimo
        text registro_invima "opcional"
        boolean activo
    }
    proveedor {
        bigint id PK
        text nombre
        text identificacion_fiscal UK "opcional"
        text telefono "opcional"
        text correo "opcional"
        text direccion "opcional"
        boolean activo
    }
    compra {
        bigint id PK
        bigint proveedor_id FK
        bigint usuario_id FK
        timestamptz fecha
        text numero_documento "opcional"
        text medio_pago
        timestamptz anulado_en "opcional"
        bigint anulado_por_id FK "opcional"
        text motivo_anulacion "opcional"
    }
    detalle_compra {
        bigint id PK
        bigint compra_id FK
        bigint producto_id FK
        integer cantidad_cajas
        integer unidades_por_caja
        numeric costo_caja
    }
    lote {
        bigint id PK
        bigint producto_id FK
        bigint detalle_compra_id FK, UK "opcional"
        text codigo_lote "opcional"
        date fecha_vencimiento "opcional"
        numeric costo_unitario
        integer cantidad_disponible
    }
    movimiento_inventario {
        bigint id PK
        bigint lote_id FK
        bigint usuario_id FK
        bigint detalle_venta_id FK "opcional"
        text tipo
        integer cantidad
        text motivo "opcional"
        text observacion "opcional"
        timestamptz fecha
    }
    sesion_caja {
        bigint id PK
        bigint usuario_apertura_id FK
        bigint usuario_cierre_id FK "opcional"
        timestamptz abierta_en
        timestamptz cerrada_en "opcional"
        numeric monto_base
        numeric efectivo_esperado "opcional"
        numeric efectivo_contado "opcional"
    }
    venta {
        bigint id PK
        bigint sesion_caja_id FK
        bigint usuario_id FK
        timestamptz fecha
        text medio_pago
        text referencia_pago "opcional"
        timestamptz anulado_en "opcional"
        bigint anulado_por_id FK "opcional"
        text motivo_anulacion "opcional"
    }
    detalle_venta {
        bigint id PK
        bigint venta_id FK
        bigint lote_id FK
        integer cantidad
        numeric precio_unitario
    }
    categoria_gasto {
        bigint id PK
        text nombre UK
    }
    gasto {
        bigint id PK
        bigint categoria_gasto_id FK
        bigint usuario_id FK
        timestamptz fecha
        numeric valor
        text medio_pago
        text numero_soporte "opcional"
        text descripcion "opcional"
        timestamptz anulado_en "opcional"
        bigint anulado_por_id FK "opcional"
        text motivo_anulacion "opcional"
    }
    movimiento_caja {
        bigint id PK
        bigint sesion_caja_id FK
        bigint usuario_id FK
        bigint venta_id FK "opcional"
        bigint compra_id FK "opcional"
        bigint gasto_id FK "opcional"
        text tipo
        numeric monto
        text motivo "opcional"
        timestamptz fecha
    }
    historial_cambio {
        bigint id PK
        bigint usuario_id FK
        text tabla
        bigint registro_id
        text campo
        text valor_anterior "opcional"
        text valor_nuevo "opcional"
        text motivo "opcional"
        timestamptz fecha
    }
    operacion_procesada {
        uuid clave PK
        bigint usuario_id FK
        timestamptz fecha
    }
```

## 3. Convenciones

- Tablas en singular y en `snake_case`. La llave primaria es `id` (`bigint` autogenerado; la excepción es `operacion_procesada`, cuya llave es `clave`) y las foráneas se llaman `<tabla>_id` (o indican su papel, como `anulado_por_id`).
- Dinero: `numeric(14,2)`. Costo unitario: `numeric(14,4)`, para no perder decimales al dividir una caja. Tarifa de IVA: `numeric(5,2)`.
- Fechas con hora: `timestamptz`. Vencimientos: `date`. Cantidades: `integer`.
- El "día" de una venta, gasto, ajuste o vencimiento se toma en hora de Colombia (`America/Bogota`).
- Todo atributo es obligatorio salvo los marcados como "opcional".
- Las llaves foráneas usan `ON DELETE RESTRICT`: no se puede borrar algo que tiene historial.

## 4. Diccionario de datos

### Catálogo

| Tabla | Para qué sirve | Atributos que necesitan explicación |
|---|---|---|
| `usuario` | Quién usa el sistema | `rol`: `administrador` o `vendedor`. `contrasena_hash`: la contraseña cifrada de forma irreversible. `nombre_usuario` no distingue mayúsculas. |
| `categoria` | Agrupa productos | |
| `marca` | Marca o laboratorio | |
| `producto` | Cada artículo que se vende, por unidad | `tarifa_iva`: 0 por defecto. `stock_minimo`: cantidad que dispara la alerta. |
| `proveedor` | A quién se le compra | `identificacion_fiscal`: NIT o cédula. |

### Inventario

| Tabla | Para qué sirve | Atributos que necesitan explicación |
|---|---|---|
| `compra` | Encabezado de un ingreso de mercancía | `medio_pago`: `efectivo`, `tarjeta` o `transferencia`. |
| `detalle_compra` | Renglón de una compra | `costo_caja`: valor pagado por caja. Si se compran unidades sueltas, `unidades_por_caja` es 1. |
| `lote` | Unidades de un producto con el mismo origen y vencimiento | `detalle_compra_id`: vacío en lotes sin compra (inventario inicial o corrección). `codigo_lote`: el del fabricante. `costo_unitario`: el costo que usa la ganancia. `cantidad_disponible`: saldo actual. |
| `movimiento_inventario` | Bitácora de entradas y salidas | `cantidad`: positiva si entra, negativa si sale. |

**Tipos de movimiento de inventario**

| `tipo` | Signo | Referencia |
|---|---|---|
| `inicial` | + | Ninguna |
| `compra` | + | El lote lleva a la compra |
| `venta` | − | `detalle_venta_id` |
| `ajuste` | + o − | Exige `motivo` |
| `anulacion_compra` | − | El lote lleva a la compra |
| `anulacion_venta` | + | `detalle_venta_id` |

**Motivos de ajuste**

| `motivo` | Signo | ¿Afecta la ganancia? |
|---|---|---|
| `danado`, `vencido`, `perdido`, `consumo_interno` | − | Sí |
| `conteo` (diferencia física real) | + o − | Sí |
| `error_registro` (cantidad mal digitada) | + o − | No |

### Ventas, gastos y caja

| Tabla | Para qué sirve | Atributos que necesitan explicación |
|---|---|---|
| `sesion_caja` | Un turno de caja | Los datos de cierre quedan vacíos mientras la caja está abierta. |
| `venta` | Encabezado de una venta | `medio_pago`: `efectivo`, `tarjeta` o `transferencia`; uno por venta. `referencia_pago`: número de comprobante. |
| `detalle_venta` | Renglón de una venta | `precio_unitario`: copia del precio al momento de vender. |
| `categoria_gasto` | Clasifica gastos | |
| `gasto` | Pago que no es mercancía | `medio_pago`: los mismos tres valores. |
| `movimiento_caja` | Cada entrada o salida de efectivo | `monto`: positivo si entra, negativo si sale. |

**Tipos de movimiento de caja**

| `tipo` | Signo | Referencia |
|---|---|---|
| `venta` | + | `venta_id` |
| `compra` | − | `compra_id` |
| `gasto` | − | `gasto_id` |
| `ingreso` | + | Ninguna; exige `motivo` |
| `retiro` | − | Ninguna; exige `motivo` |
| `anulacion_venta` | − | `venta_id` |
| `anulacion_compra` | + | `compra_id` |
| `anulacion_gasto` | + | `gasto_id` |

### Historial de cambios

`historial_cambio` guarda una fila por cada campo modificado: qué registro (`tabla` y `registro_id`), valor anterior, valor nuevo, quién y cuándo. `registro_id` no es llave foránea porque apunta a tablas distintas.

| `tabla` | Qué se registra | `motivo` |
|---|---|---|
| `usuario`, `categoria`, `marca`, `producto`, `proveedor`, `categoria_gasto` | Cualquier edición | Opcional |
| `detalle_compra` | `costo_caja` | Obligatorio |
| `lote` | `costo_unitario`, `codigo_lote`, `fecha_vencimiento` | Obligatorio |

En las dos últimas filas, esos son los **únicos** datos de inventario confirmados que se pueden corregir. Un cambio de contraseña se registra sin guardar ningún valor.

### Operaciones procesadas

`operacion_procesada` guarda la clave que envía la pantalla al registrar o anular. Se inserta en la misma transacción que la operación, así que una clave repetida no se procesa dos veces. Se crea con `db/cambios/001_operaciones.sql`; **todavía no está en `db/esquema.sql`**.

### Anulaciones

`compra`, `venta` y `gasto` tienen `anulado_en`, `anulado_por_id` y `motivo_anulacion`. Los tres están vacíos (vigente) o los tres llenos (anulado).

## 5. Decisiones de diseño

1. **Cada renglón de compra crea su propio lote.** Si el mismo lote del fabricante llega dos veces a distinto costo, los costos no se mezclan.
2. **Inventario inicial.** Lo que ya está en la tienda se carga como lotes sin compra, con un movimiento `inicial` y el costo que indique el administrador.
3. **El costo vive en el lote** y solo cambia para corregir un error, así que cada venta no necesita copiarlo. Una corrección recalcula la ganancia de las ventas ya hechas, porque el costo anterior nunca fue real. El precio sí se copia en `detalle_venta`, porque el del catálogo cambia.
4. **Lo que se puede calcular no se guarda:** totales de compra y venta, existencias por producto, ganancia y diferencia de caja.
5. **Tres excepciones a lo anterior.** `lote.cantidad_disponible` evita sumar todo el historial en cada venta y permite impedir saldos negativos. `lote.costo_unitario` sirve también para lotes sin compra y se puede corregir. `sesion_caja.efectivo_esperado` deja fija la cifra con la que se cerró la caja.
6. **Una venta que toma de dos lotes** tiene dos renglones.
7. **La caja solo cuenta efectivo que pasa por ella.** Una compra o gasto en efectivo sin `movimiento_caja` se pagó con dinero de otra parte o tiene total 0.
8. **Anulaciones completas.** Una compra solo se anula si sus lotes nunca tuvieron ventas (ni siquiera anuladas) ni ajustes.
9. **IVA.** La tienda no es responsable de IVA: la tarifa queda en 0 y el costo de compra se registra con el IVA que cobre el proveedor incluido. En la fase 2 se agregará el IVA de cada venta, con 0 para el historial.

**Cálculos principales**

- Unidades que entran = `cantidad_cajas × unidades_por_caja`.
- Costo unitario al crear el lote = `costo_caja ÷ unidades_por_caja`.
- Existencias de un producto = suma de `cantidad_disponible` de sus lotes. Para vender y para la alerta de stock bajo se excluyen los vencidos.
- Un lote está **vencido** cuando `fecha_vencimiento` es anterior a hoy: el día del vencimiento todavía se puede vender.
- Total de una venta = suma de `cantidad × precio_unitario`.
- Total de una compra = suma de `cantidad_cajas × costo_caja`.
- Ganancia estimada = ventas − costo de lo vendido − gastos − pérdida neta por ajustes. Solo cuentan ventas y gastos **vigentes**. La pérdida neta es la suma de `−cantidad × costo_unitario` de los ajustes, sin los de `error_registro`.
- Valor del inventario = suma de `cantidad_disponible × costo_unitario`. Incluye lo vencido que aún no se haya ajustado.
- Efectivo esperado = `monto_base` + suma de `monto` de los movimientos de la sesión.

## 6. Cómo se garantizan las reglas

### En la base de datos

- `cantidad_disponible >= 0`.
- Mayores que 0: `cantidad_cajas`, `unidades_por_caja`, `detalle_venta.cantidad` y `gasto.valor`.
- Sin negativos: precios, costos, IVA, stock mínimo, `monto_base` y `efectivo_contado`.
- `cantidad` y `monto` de los movimientos son distintos de 0, y el signo, la referencia y el motivo corresponden a su `tipo`.
- `rol` y `medio_pago` solo admiten los valores definidos.
- Un lote y su renglón de compra son del mismo producto: llave foránea compuesta (`detalle_compra_id`, `producto_id`).
- Un movimiento de inventario es del mismo lote que su renglón de venta: llave foránea compuesta (`detalle_venta_id`, `lote_id`).
- Cada lote tiene como máximo un movimiento `inicial`, uno `compra` y uno `anulacion_compra` (índice único parcial sobre `lote_id` y `tipo`).
- Un mismo renglón de venta, venta, compra o gasto no puede tener dos movimientos del mismo tipo.
- Solo puede haber una caja abierta (índice único parcial), y sus datos de cierre se llenan todos a la vez.
- No se repite el número de documento de un mismo proveedor entre compras vigentes.
- No se repite el nombre de usuario, sin distinguir mayúsculas (índice único sobre `lower(nombre_usuario)`).
- Los tres campos de anulación están todos vacíos o todos llenos.
- `historial_cambio.motivo` es obligatorio para `detalle_compra` y `lote`.
- Ningún valor de dinero, costo o porcentaje admite `NaN`.
- Los nombres, motivos y el hash de la contraseña no pueden estar vacíos ni tener solo espacios.
- No se repiten los nombres de categoría, marca ni categoría de gasto, sin distinguir mayúsculas ni espacios sobrantes (las tildes sí se distinguen).

### En la aplicación, dentro de una transacción

Estas reglas involucran varias filas o dependen de quién actúa, y las restricciones simples no las cubren. La lista completa de validaciones requeridas está en [PRD.md](PRD.md), sección 6.

**Inventario**

- El movimiento y el saldo del lote se guardan juntos, bloqueando la fila del lote. El saldo siempre es la suma de sus movimientos.
- Una compra o venta tiene al menos un renglón, y cada renglón de compra tiene su lote.
- No vender lotes vencidos y sugerir primero el que vence antes.
- Una compra solo se anula si sus lotes no tienen ventas ni ajustes. Un lote de una compra anulada no admite ajustes ni correcciones.
- Para agregar un producto que faltó registrar en una compra que ya no se puede anular, el administrador crea un lote sin compra con un ajuste `error_registro`.

**Caja**

- Todo movimiento de caja se registra en la caja abierta. Una caja cerrada no admite movimientos ni ventas, y sus datos no se corrigen.
- Para vender, con cualquier medio de pago, debe haber una caja abierta.
- Solo hay movimiento de caja si el pago es en efectivo. Toda venta en efectivo genera el suyo por el total. Si el total es 0 no hay movimiento, porque el monto no puede ser 0.
- Al anular, se crea el movimiento contrario, por el mismo valor, **solo si existe el movimiento original**. En ese caso se exige una caja abierta. Si no, solo se marca como anulado.
- Un movimiento `ingreso` o `retiro` equivocado se corrige con el movimiento contrario, indicando el motivo.

**Correcciones**

- Todo cambio de los descritos en `historial_cambio` se guarda junto con su registro, en la misma transacción.
- Al corregir `costo_caja` se recalcula el `costo_unitario` de su lote. El `costo_unitario` también se puede corregir solo, por ejemplo si las unidades por caja se digitaron mal.
- Las cantidades no se corrigen en la compra: se ajusta el lote con `error_registro`.
- Corregir un costo **no crea ni modifica movimientos de caja**.

**Permisos**

- Los permisos por rol (ver [PRD.md](PRD.md), sección 3) y la prohibición de editar registros confirmados fuera de las correcciones permitidas.
- Un usuario inactivo no puede entrar al sistema.
- El vendedor solo consulta las ventas de la caja abierta y no ve el detalle de las compras pagadas desde ella.

**Fechas y repeticiones**

- `compra.fecha` y `gasto.fecha` pueden ser anteriores a hoy, salvo si se pagan desde la caja; nunca futuras. Los movimientos usan la hora del registro.
- Una misma operación no se registra dos veces (`operacion_procesada`).

### Permisos de la base de datos

La aplicación se conecta con un rol que no puede borrar y solo actualiza lo que se puede corregir. El detalle está en [ARQUITECTURA.md](ARQUITECTURA.md), sección 5 (`db/cambios/002_permisos.sql`).

### Índices

Llaves foráneas, `lote (producto_id, fecha_vencimiento)`, `venta (fecha)`, `gasto (fecha)` e `historial_cambio (tabla, registro_id)`.

## 7. Confirmado y supuestos

**Confirmado:**

- Cada venta, compra o gasto usa un solo medio de pago.
- Una compra solo se anula si sus lotes no tienen ventas ni ajustes.
- Corregir un costo mal digitado recalcula la ganancia de las ventas ya hechas.

**Supuestos:**

- Solo se venden unidades, no cajas completas.
- Hay una sola caja.
- Puede haber productos sin fecha de vencimiento.
- Solo el administrador anula y corrige.

**Limitaciones aceptadas:**

- Las cantidades registradas en una compra no se editan; si estaban mal, el total de esa compra conserva el error.
- El proveedor, el número de documento y el medio de pago de una compra, y los datos de un cierre de caja, no se corrigen. Una compra intacta se puede anular y registrar de nuevo.
- El dinero base de una caja no se edita; una diferencia se compensa con un `ingreso` o `retiro`.
