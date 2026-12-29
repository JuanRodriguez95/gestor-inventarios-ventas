# PRD inicial: Sistema de inventario para tienda naturista

| | |
|---|---|
| **Versión** | 0.7 (borrador) |
| **Fecha** | 29 de diciembre de 2026 |
| **Fase** | MVP, enfocado en el diseño de la base de datos |

## 1. Contexto y problema

Una tienda naturista vende suplementos, vitaminas, plantas medicinales, alimentos saludables y productos de cuidado personal. Muchos de ellos **tienen fecha de vencimiento**. Sin un sistema, es difícil saber cuánto hay de cada producto, qué está por vencer, qué hay que volver a comprar y cuánto se está ganando.

## 2. Objetivos del MVP

1. Saber en todo momento cuántas unidades hay de cada producto.
2. Evitar pérdidas por productos vencidos.
3. Avisar cuando un producto se está agotando.
4. Registrar compras y ventas, con un historial que permita saber qué pasó, cuándo y quién lo hizo.
5. Controlar el dinero de la caja y los gastos del negocio.

## 3. Usuarios del sistema

| Usuario | Qué hace |
|---|---|
| **Administrador** | Dueño o encargado. Tiene acceso a todo: productos, precios, compras, ajustes, anulaciones, correcciones, gastos, usuarios y reportes. |
| **Vendedor** | Abre y cierra la caja, registra ventas, ingresos y retiros, y consulta productos, precios y existencias. De las ventas solo ve las de la caja abierta; en la caja ve el tipo y monto de cada movimiento, sin el detalle de las compras. No puede cambiar precios, anular, corregir, ajustar el inventario ni ver costos. |

Hay una sola caja: cualquier usuario activo puede vender en la caja abierta, y la cierra quien la abrió o el Administrador.

## 4. Funcionalidades

**Prioridad:** *Esencial* = sin ella el sistema no sirve. *Importante* = entra en el MVP, pero puede construirse al final.

### F01. Usuarios y acceso (Esencial)
Cada persona entra con su propio usuario y contraseña. Según su rol (Administrador o Vendedor) puede hacer unas cosas u otras. Así queda registrado quién hizo cada venta o cambio. Un usuario que ya no trabaja en la tienda se desactiva, no se borra, para conservar su historial.

La contraseña tiene mínimo 8 caracteres y cada usuario puede cambiar la suya. La sesión se cierra tras 60 minutos sin actividad y como máximo a las 12 horas.

### F02. Catálogo de productos (Esencial)
Es la lista de todo lo que la tienda vende. Permite crear, consultar, editar y desactivar productos. De cada uno se guarda nombre, descripción, categoría, marca, presentación (por ejemplo, "frasco de 60 cápsulas"), código de barras, precio de venta, cantidad mínima deseada y registro sanitario cuando aplique.

Cada presentación es un producto distinto: la miel de 250 g y la miel de 500 g tienen existencias y precios separados.

El producto es siempre la **unidad que se vende** y las existencias se cuentan en unidades enteras (no hay venta a granel). El registro sanitario corresponde al INVIMA y cada producto tiene una tarifa de IVA, que queda en 0 % porque la tienda no es responsable de IVA.

### F03. Categorías y marcas (Esencial)
Permiten agrupar los productos (vitaminas, infusiones, aceites, cosmética natural) e identificar la marca o laboratorio. Sirven para buscar más rápido y para saber qué grupos se venden más. No se pueden repetir sus nombres, aunque cambien las mayúsculas o los espacios.

### F04. Proveedores (Esencial)
Registro de las empresas o personas a quienes se les compra: nombre, identificación fiscal, teléfono, correo y dirección. Permite saber a quién volver a pedir un producto y a qué precio se le compró.

### F05. Registro de compras (Esencial)
Cuando llega mercancía (siempre pagada de contado), se anota el medio de pago, de qué proveedor viene, qué productos trae, cuántos y a qué costo, y el número de lote y la fecha de vencimiento de cada uno cuando los tenga. Al confirmar la compra, las existencias **suben automáticamente**. Se puede registrar con una fecha anterior, salvo que se pague desde la caja.

Se puede **comprar por caja y vender por unidad**: se anota el número de cajas, las unidades por caja y el costo de cada caja, y el sistema calcula las unidades que entran y el costo por unidad. Ejemplo: 3 cajas de 12 unidades a $120.000 cada una ingresan 36 unidades a $10.000 cada una.

Una compra solo se puede **anular** si de ella no se ha vendido ni ajustado nada (una venta anulada también cuenta). En otro caso, las cantidades se corrigen con un ajuste (F08) y el costo, número de lote o vencimiento como indica F14.

### F06. Control de lotes y vencimientos (Esencial)
Un **lote** es un grupo de unidades de un producto que ingresaron juntas, con el mismo vencimiento y costo. Cada renglón de una compra crea un lote nuevo, aunque el fabricante repita su número de lote, para no mezclar costos. Un mismo producto puede tener varios lotes en el estante. El sistema:

- Muestra cuántas unidades quedan de cada lote.
- Alerta sobre los lotes que vencen pronto, en dos niveles: **preventiva** cuando faltan 180 días o menos y **urgente** cuando faltan 90 o menos.
- Sugiere vender primero lo que vence antes.
- Impide vender lotes vencidos. El día del vencimiento todavía se puede vender.

### F07. Registro de ventas (Esencial)
El vendedor busca los productos por nombre o código de barras, indica las cantidades y el medio de pago (uno solo por venta: efectivo, tarjeta o transferencia) y, si quiere, el número de comprobante del pago. El sistema calcula el total y **descuenta las existencias automáticamente**. No permite vender más de lo que hay. Si hay un error, el Administrador **anula** la venta (no se borra) y las unidades regresan al inventario.

El pago con tarjeta o transferencia solo se **registra**: el sistema no se conecta con datáfonos ni bancos.

### F08. Ajustes de inventario (Esencial)
Sirve para corregir diferencias entre lo que dice el sistema y lo que hay en el estante: productos dañados, vencidos, perdidos, de consumo interno, diferencias de conteo o cantidades mal digitadas (error de registro). Cada ajuste exige un motivo y solo lo hace el Administrador.

Si en una compra que ya no se puede anular faltó registrar un producto, el Administrador crea su lote sin compra, con un ajuste por error de registro. El total de esa compra no cambia.

Al empezar a usar el sistema, el Administrador carga el **inventario inicial**: lo que ya hay en la tienda, con su costo y, cuando los tenga, lote y vencimiento.

### F09. Historial de movimientos (Esencial)
Es la "bitácora" del inventario. Cada entrada o salida (inventario inicial, compra, venta, anulación, ajuste) queda anotada con fecha, cantidad, lote y usuario. Responde preguntas como "¿por qué faltan 3 frascos de este producto?".

### F10. Consulta de existencias y alertas de stock bajo (Esencial)
Permite ver cuánto hay de cada producto y destaca los que llegaron a su cantidad mínima, para saber qué pedir. La alerta no cuenta las unidades vencidas.

### F11. Reportes básicos (Importante)
- Ventas por día o por rango de fechas.
- Productos más y menos vendidos, y ventas por categoría.
- Valor del inventario a precio de costo.
- Ganancia estimada: ventas − costo de lo vendido − gastos − pérdida neta por ajustes, detallada por motivo. No cuentan las ventas y gastos anulados ni los ajustes por error de registro.
- Productos por vencer y pérdidas por ajustes.
- Gastos por categoría y cierres de caja con sus diferencias.

### F12. Caja (Esencial)
Al empezar el turno se **abre la caja** indicando el dinero base. Durante el turno se registran las ventas y cualquier otra entrada o salida de dinero (por ejemplo, un retiro del dueño), con su motivo. Al terminar se **cierra la caja**: se cuenta el dinero y el sistema lo compara con lo esperado, mostrando sobrantes o faltantes.

El efectivo esperado es: base + ventas en efectivo + otros ingresos + devoluciones de compras y gastos anulados − compras y gastos pagados desde la caja − retiros − devoluciones por ventas anuladas. Los pagos con tarjeta o transferencia quedan registrados, pero no cuentan como efectivo.

### F13. Gastos (Esencial)
Registro de los pagos que no son mercancía: arriendo, servicios, sueldos, transporte, etc. De cada uno se guarda fecha, categoría, valor, medio de pago, número de soporte y quién lo registró. Solo el Administrador registra gastos. Un gasto mal registrado se anula, no se borra. Se puede registrar con una fecha anterior, salvo que se pague desde la caja. Ninguna compra ni gasto admite fecha futura.

### F14. Correcciones e historial de cambios (Esencial)
El Administrador puede corregir, sin borrar nada, el **costo, el número de lote y el vencimiento** mal digitados. El medio de pago, el proveedor, el número de documento y la caja no se corrigen; una compra intacta se puede anular y registrar de nuevo. Corregir un costo no modifica la caja.

Cada corrección exige un motivo y guarda el valor anterior, el nuevo, quién la hizo y cuándo. Las ediciones de productos, proveedores, usuarios, categorías, marcas y categorías de gasto también quedan en el historial. Las cantidades se corrigen con un ajuste (F08). Corregir un costo recalcula la ganancia de las ventas ya hechas.

### F15. Avisos y confirmaciones (Importante)
- Avisa si una compra trae un lote que ya está vencido.
- Pide confirmación al guardar un precio o un costo en cero.
- Pide confirmación antes de cerrar la caja, porque el cierre no se puede corregir.

## 5. Fuera del alcance del MVP

Se pueden considerar después:

- Facturación electrónica e integración con la DIAN (ver fase 2).
- Descuentos (fase 2).
- Registro de clientes y fidelización.
- Varias sucursales o bodegas.
- Órdenes de compra anticipadas a proveedores.
- Devoluciones parciales de ventas.
- Promociones y combos.
- Contabilidad formal (ver fase 2).
- Cobro y desglose de IVA (ver fase 2).
- Pagar una venta con varios medios (fase 2).
- Conexión con datáfonos o bancos (fase 2 o posterior).
- Tienda en línea.

No habrá compras a crédito ni ventas fiadas, así que el sistema no maneja cuentas por pagar ni por cobrar.

### Fase 2: facturación electrónica, descuentos, pagos y contabilidad formal

**Facturación electrónica.** La tienda la necesitará, pero sus ingresos todavía no la hacen obligatoria. Se construirá cuando el sistema base esté establecido. Conviene revisar los topes periódicamente con el contador, porque la obligación podría llegar antes que la fase 2.

**Descuentos.** En el MVP siempre se cobra el precio del catálogo.

**IVA.** Se agregará el IVA de cada venta, con 0 para el historial.

**Pagos divididos.** Permitir varios medios de pago en una venta. Las ventas anteriores pasan a tener un solo pago.

**Contabilidad formal.**

Se prevé llevar contabilidad formal, pero después del MVP. La propuesta es **no construir un programa contable propio**, sino exportar ventas, compras, gastos y caja al software contable que use el contador. La tienda todavía no tiene contador, así que esta definición se aplaza. Cuando lo tenga, habrá que confirmar qué datos necesita (impuestos, identificación de terceros, numeración de documentos) y ampliar el esquema. Los registros anteriores podrían quedar sin esos datos.

## 6. Reglas del negocio

La base de datos y el sistema deben garantizar siempre que:

1. Las existencias de un lote nunca sean negativas, incluso si dos personas venden al mismo tiempo.
2. Todo cambio en las existencias genere un movimiento de inventario.
3. Las compras, ventas, gastos, cierres de caja y movimientos confirmados no se borren ni se editen; los errores se arreglan con una anulación, un ajuste, un movimiento contrario o una de las correcciones de F14.
4. Los productos, proveedores y usuarios con historial se desactiven en lugar de eliminarse.
5. Cada venta conserve el precio y el costo del momento, aunque después cambien. La única excepción es la corrección de un costo mal digitado, que queda en el historial.
6. No se vendan lotes vencidos.
7. No se repitan los códigos de barras, los nombres de usuario ni los nombres de categoría, marca y categoría de gasto.
8. Las contraseñas nunca se guarden en texto legible.
9. No se registren ventas sin una caja abierta, y una caja cerrada no admita más operaciones.
10. La anulación que devuelva efectivo de la caja se registre en la caja abierta actual; si no hay ninguna, primero se abre.
11. Solo los pagos en efectivo generen movimientos de caja. Una operación con total 0 no genera ninguno.
12. La caja nunca quede con efectivo esperado negativo.

### Validaciones requeridas en la aplicación

La base de datos no puede garantizar estas validaciones por sí sola con sus restricciones actuales. La aplicación debe cumplirlas en el servidor, no solo en la pantalla.

**Inventario**

- Guardar cada movimiento y el saldo de su lote en la misma transacción.
- No registrar dos veces la misma operación por un doble clic o un reintento.
- Bloquear la fila del lote antes de descontar, para que dos ventas simultáneas no tomen las mismas unidades.
- La cantidad del movimiento es igual a la del renglón de venta, o a cajas × unidades por caja en una compra.
- Todo lote se crea junto con su movimiento (`compra`, `inicial` o `ajuste`).
- Toda compra y venta tiene al menos un renglón, y cada renglón de compra tiene su lote.
- No vender lotes vencidos, según la fecha de Colombia, y sugerir primero el que vence antes.

**Caja y dinero**

- No vender sin una caja abierta ni registrar movimientos en una caja cerrada.
- Solo los pagos en efectivo generan movimiento de caja, y toda venta en efectivo con total mayor que 0 genera el suyo.
- Al registrar una venta, compra o gasto, el monto del movimiento es igual a su total.
- Rechazar cualquier retiro, compra, gasto o devolución mayor que el efectivo esperado de la caja. Si hace falta dinero, primero se registra un ingreso.
- Calcular el efectivo esperado a partir de los movimientos al cerrar.
- Bloquear la sesión de caja al vender, mover efectivo y cerrar.

**Anulaciones y correcciones**

- Anular en una sola transacción: marcar el documento, devolver las unidades y revertir la caja.
- Solo crear movimientos de anulación para un documento anulado, y por el mismo valor del original.
- No anular compras cuyos lotes tengan ventas (aunque estén anuladas) o ajustes.
- No ajustar ni corregir lotes de compras anuladas.
- Al corregir el costo por caja, recalcular el costo unitario del lote.
- Guardar cada cambio junto con su registro en el historial.
- No editar ni borrar registros confirmados ni el historial, salvo lo permitido en F14, los datos de anulación, el saldo del lote y el cierre de la caja.

**Usuarios y permisos**

- El vendedor no cambia precios, anula, corrige, ajusta el inventario ni ve costos.
- Solo el Administrador registra compras y gastos.
- La caja la cierra quien la abrió o el Administrador.
- Un usuario inactivo no puede entrar al sistema.
- Guardar las contraseñas con un algoritmo de hash seguro (Argon2 o bcrypt).
- No desactivar ni cambiar el rol del último administrador activo.
- No vender ni comprar productos inactivos, ni comprar a proveedores inactivos.

**Datos de entrada**

- Guardar los campos opcionales vacíos como `NULL`, no como texto vacío. Si no, el segundo producto sin código de barras se rechaza por repetido.
- Tomar el precio de la venta del catálogo, nunca del dato que envíe el navegador.

## 7. Entidades de la base de datos

Una **entidad** es un tipo de información que el sistema guarda (normalmente, una tabla).

| # | Entidad | Para qué sirve |
|---|---|---|
| 1 | **Usuario** | Guarda quién puede entrar al sistema, su rol (Administrador o Vendedor) y si está activo. |
| 2 | **Categoría** | Agrupa productos similares. |
| 3 | **Marca** | Identifica la marca o laboratorio que fabrica el producto. |
| 4 | **Producto** | El catálogo: describe cada artículo que se vende, su precio de venta y su cantidad mínima. |
| 5 | **Proveedor** | Datos de quienes abastecen la tienda. |
| 6 | **Lote** | Unidades de un producto que ingresaron juntas, con el mismo vencimiento y costo. Lleva la cantidad disponible; el total de un producto es la suma de sus lotes. |
| 7 | **Compra** | El encabezado de cada ingreso de mercancía: proveedor, fecha, documento de respaldo, medio de pago y quién la registró. |
| 8 | **Detalle de compra** | Cada renglón de una compra: producto, número de cajas, unidades por caja y costo por caja. Cada uno crea un lote. |
| 9 | **Venta** | El encabezado de cada venta: fecha, vendedor, medio de pago, comprobante y datos de anulación si la hubo. |
| 10 | **Detalle de venta** | Cada renglón de una venta: lote del que salió (que indica el producto y su costo), cantidad y precio del momento. |
| 11 | **Movimiento de inventario** | Bitácora de todas las entradas y salidas de cada lote: tipo, cantidad, motivo, fecha y usuario. |
| 12 | **Sesión de caja** | Cada turno de caja: quién la abrió y cerró, dinero base, fecha de apertura y cierre, efectivo esperado y contado. |
| 13 | **Movimiento de caja** | Cada entrada o salida de efectivo de una sesión: ventas, compras, gastos, anulaciones, retiros u otros ingresos. |
| 14 | **Categoría de gasto** | Clasifica los gastos (arriendo, servicios, sueldos, etc.). |
| 15 | **Gasto** | Cada pago que no es mercancía: categoría, valor, fecha, medio de pago, soporte, usuario y datos de anulación si la hubo. |
| 16 | **Historial de cambios** | Cada corrección o edición: qué se cambió, valor anterior y nuevo, motivo, usuario y fecha. |

Además hay una tabla técnica, `operacion_procesada`, que evita registrar dos veces una operación.

Los totales y diferencias no se guardan: se calculan. El detalle de atributos y relaciones está en [MER.md](MER.md).

### Cómo se relacionan (resumen)

- Una **categoría** y una **marca** agrupan muchos **productos**.
- Un **producto** puede tener varios **lotes**.
- Un **proveedor** tiene muchas **compras**, y cada compra varios **detalles**.
- Una **venta** tiene varios **detalles**, y cada detalle sale de un **lote**.
- Cada **movimiento** afecta un lote y lo registra un **usuario**.
- Una **sesión de caja** tiene muchas **ventas** y **movimientos de caja**.
- Una **categoría de gasto** agrupa muchos **gastos**.
- Las ventas, compras y gastos en efectivo pagados desde la caja generan un **movimiento de caja**.
- Cada registro del **historial de cambios** lo hace un **usuario**.

## 8. Supuestos y preguntas por resolver

**Confirmado:**

- La tienda está en Colombia (moneda: peso colombiano) y no es responsable de IVA.
- No vende a granel, compra por caja y vende por unidad.
- No maneja crédito ni fiado.
- La facturación electrónica y los descuentos quedan para la fase 2.
- La base de datos será PostgreSQL.
- Cada renglón de compra crea un lote con su propio costo.
- Cada venta, compra o gasto usa un solo medio de pago.
- Una compra solo se anula si sus lotes no tienen ventas ni ajustes.
- Corregir un costo mal digitado recalcula la ganancia de las ventas ya hechas.
- Los vencimientos se avisan a los 180 días (preventivo) y a los 90 días (urgente).

**Supuestos:** una sola tienda, una sola caja, dos roles, solo se venden unidades (no cajas completas), puede haber productos sin fecha de vencimiento y solo el Administrador anula y corrige.

**Aplazado:** qué datos necesita el contador y qué software contable usa, hasta que la tienda tenga uno.

## 9. Criterios de éxito del MVP

- Las existencias del sistema coinciden con el conteo físico.
- Se puede saber en menos de un minuto qué productos están por agotarse o por vencer.
- Cualquier diferencia de inventario se puede rastrear en el historial de movimientos.

## 10. Próximos pasos

1. Construir la aplicación sobre el esquema ([db/esquema.sql](db/esquema.sql), ya probado con [db/pruebas.sql](db/pruebas.sql)) cumpliendo las validaciones de la sección 6, como indica [ARQUITECTURA.md](ARQUITECTURA.md).
