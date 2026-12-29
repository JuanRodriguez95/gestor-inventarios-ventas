# Arquitectura: inventario para tienda naturista

| | |
|---|---|
| **Versión** | 1.1 (borrador) |
| **Fecha** | 29 de diciembre de 2026 |
| **Documentos base** | [PRD.md](PRD.md), [MER.md](MER.md), [db/esquema.sql](db/esquema.sql) |
| **Referencia de forma** | [DocumentosReferencia/architecture.md](DocumentosReferencia/architecture.md) |

## 1. Introducción

Este documento define **cómo** se construye el sistema. El **qué** está en el PRD y el modelo de datos en el MER; aquí no se repiten.

**Si dos documentos se contradicen:** las reglas del negocio las manda el PRD, los datos `db/esquema.sql` y la forma de construir este documento. La contradicción se corrige antes de programar la parte afectada. Las ya detectadas están en la sección 20.

**Punto de partida:** proyecto nuevo, sin plantillas. El esquema ya existe. Aún no hay código de aplicación.

| Versión | Fecha | Cambio |
|---|---|---|
| 1.0 | 2026-12-29 | Primera versión |
| 1.1 | 2026-12-29 | Decisiones confirmadas; huecos de la revisión cerrados |

## 2. Arquitectura general

Un **monolito modular**: una sola aplicación que sirve la interfaz y la API, con una base PostgreSQL.

```mermaid
graph LR
    U[Navegador] -->|HTTPS, mismo origen| A
    subgraph A[Aplicación ASP.NET Core .NET 10]
        S[Archivos de React en wwwroot]
        API[API /api]
    end
    API -->|EF Core + Npgsql| DB[(PostgreSQL 18)]
    B[Respaldo diario pg_dump] --- DB
```

**Etapas de despliegue**

1. **Inicial:** en el PC de la tienda, accesible solo desde ese equipo. Funciona sin internet.
2. **Posterior:** en la nube, con el mismo código. Solo cambia la configuración (sección 14).

**Por qué no microservicios:** hay una tienda, una caja y pocos usuarios, y una venta modifica inventario y caja en la misma transacción.

**Patrones**

| Patrón | Uso |
|---|---|
| Módulos por funcionalidad | Cada área agrupa sus endpoints, validadores y operaciones |
| Minimal API | Sin controladores MVC |
| Lecturas y escrituras separadas | Funciones distintas, sin librería de CQRS ni mediador |
| `DbContext` directo | Sin capa de repositorios |
| Reglas en dos niveles | Restricciones en la base; lo que involucra varias filas o depende del usuario, en una transacción de la aplicación |

## 3. Tecnología

| Categoría | Tecnología | Versión | Para qué |
|---|---|---|---|
| Lenguaje y plataforma | C# / .NET (LTS) | SDK 10.0 | Backend |
| API | ASP.NET Core Minimal API | 10 | Endpoints |
| ORM | EF Core + `Npgsql.EntityFrameworkCore.PostgreSQL` | 10.0 | Acceso a datos |
| Base de datos | PostgreSQL | 18 | Datos |
| Validación | FluentValidation | 12 | Datos de entrada |
| Contraseñas | BCrypt.Net-Next | 4.2 | Hash, factor de trabajo 12 |
| Documentación de API | Scalar (OpenAPI) | 3.6 | Solo en desarrollo |
| Pruebas backend | xUnit v3 + `WebApplicationFactory` | 4.x del paquete | Unidad e integración |
| Entorno JavaScript | Node.js (LTS) | 24 | Compilar el frontend |
| Lenguaje frontend | TypeScript estricto | 6.0 | Frontend |
| Interfaz | React | 19.3 | Componentes |
| Construcción | Vite | 8 | Desarrollo y compilación |
| Rutas | React Router | 8 | Navegación |
| Datos del servidor | TanStack Query | 5 | Consultas y mutaciones |
| Formularios | React Hook Form + Zod | 7 y 4 | Validación en pantalla |
| Estilos | Tailwind CSS | 4.3 | Estilos |
| Componentes | shadcn/ui | CLI 4 | Base accesible, copiada al repositorio |
| Pruebas frontend | Vitest + React Testing Library | 5 y 16 | Componentes y utilidades |

Las versiones exactas quedan fijadas en los archivos de proyecto y en `package-lock.json` al crear la base. Cambiar de versión mayor es una decisión explícita.

**No se usa:** Next.js, microservicios, submódulos de Git, linq2db, DynamicLinq, LinqKit, mediador, AutoMapper, EF InMemory, migraciones de EF, Zustand, Axios, Redis, colas, Serilog, Docker (en el MVP).

## 4. Modelo de datos

Las 16 entidades del negocio y la tabla técnica `operacion_procesada`, sus atributos y relaciones están en el [MER](MER.md). Correspondencia de tipos:

| PostgreSQL | C# | JSON |
|---|---|---|
| `bigint` | `long` | número |
| `integer` | `int` | número |
| `dinero` `numeric(14,2)` | `decimal` | número, máximo 2 decimales |
| `costo` `numeric(14,4)` | `decimal` | número, máximo 4 decimales |
| `porcentaje` `numeric(5,2)` | `decimal` | número, máximo 2 decimales |
| `texto`, `text` | `string` | texto |
| `timestamptz` | `DateTimeOffset` (UTC) | ISO 8601 |
| `date` | `DateOnly` | `AAAA-MM-DD` |

**Reglas de datos**

- El "día" y "hoy" se calculan en `America/Bogota` en el servidor, nunca con la hora del navegador.
- Las entradas con más decimales de los permitidos se **rechazan**, no se redondean.
- `costo_unitario = costo_caja ÷ unidades_por_caja`, redondeado a 4 decimales, mitad hacia arriba. El total de la compra se calcula con `costo_caja`.
- Todo texto se recorta (espacios al inicio y final). Un opcional vacío se guarda como `NULL`.
- `cajas × unidades_por_caja` y los saldos no pueden superar el máximo de `int`.

## 5. Base de datos

`db/esquema.sql` es la fuente de la verdad. EF Core **se ajusta al esquema**; no lo genera.

- **Mapeo:** entidades escritas a partir del esquema (se puede partir de `dotnet ef dbcontext scaffold`). Una prueba de integración lee y escribe cada tabla. Comprobar en la primera etapa el mapeo de los dominios `dinero`, `costo`, `porcentaje` y `texto`, las llaves compuestas y las columnas `GENERATED ALWAYS`.
- **Cambios de esquema:** scripts numerados en `db/cambios/NNN_descripcion.sql`, cada uno en una transacción, aplicados en orden con `psql -v ON_ERROR_STOP=1`. No se edita `esquema.sql` una vez haya datos reales. Antes de aplicar un cambio en la tienda se hace un respaldo.
- **Concurrencia en ediciones:** `usuario`, `categoria`, `marca`, `producto`, `proveedor` y `categoria_gasto` usan `xmin` como marca de versión. La API la entrega como `version` y el `PUT` la devuelve; si otro usuario cambió el registro, responde 409.
- **Historial:** solo se escribe una fila si el valor cambia. Fechas como `AAAA-MM-DD`, números con punto decimal y sin separador de miles, booleanos como `true` o `false`.

### Cambios que exige esta arquitectura

**`001_operaciones.sql`**: evita registrar dos veces una operación por doble clic o reintento de red.

```sql
CREATE TABLE operacion_procesada (
    clave      uuid        PRIMARY KEY,
    usuario_id bigint      NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    fecha      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON operacion_procesada (usuario_id);
```

**`002_permisos.sql`**: la aplicación se conecta con el rol `inventario_app`, que no es superusuario ni dueño de las tablas y no puede borrar. La contraseña del rol se asigna aparte y no se guarda en el repositorio. El rol es común a todo el servidor, así que el script solo lo crea si no existe.

| Permiso | Tablas |
|---|---|
| `SELECT`, `INSERT` | Todas |
| `UPDATE` completo | `usuario`, `categoria`, `marca`, `producto`, `proveedor`, `categoria_gasto` |
| `UPDATE` de columnas | `compra`, `venta`, `gasto` (las tres de anulación); `lote` (`cantidad_disponible`, `costo_unitario`, `codigo_lote`, `fecha_vencimiento`); `detalle_compra` (`costo_caja`); `sesion_caja` (las cuatro de cierre) |
| Sin `UPDATE` | `detalle_venta`, `movimiento_inventario`, `movimiento_caja`, `historial_cambio`, `operacion_procesada` |
| `DELETE` | Ninguna |

En consecuencia, nada se borra. Una categoría, marca o categoría de gasto mal escrita se renombra.

## 6. Especificación de la API

### Convenciones

- Prefijo `/api`, JSON en `camelCase`, nombres en español; las colecciones en plural.
- Todo exige sesión, salvo `POST /api/auth/login`, `GET /api/auth/antiforgery` y `/health/*`.
- Todo `POST`, `PUT` y `PATCH` exige el encabezado `X-CSRF-TOKEN`. El token depende de la sesión: se vuelve a pedir después de entrar o salir.
- Exigen además `Idempotency-Key` (UUID) los `POST` de compras, ventas y gastos y sus anulaciones, `inventario/inicial`, `inventario/ajustes` y `caja/movimientos`. La apertura y el cierre de caja no la necesitan: no pueden repetirse. La interfaz genera uno por formulario y lo repite en los reintentos. Si la respuesta es `operacion_repetida`, la operación ya quedó registrada: la pantalla lo informa y no la reenvía con otra clave.
- Listas: `?pagina=1&tamano=50` (máximo 200); responden `{ "items": [], "total": 0 }`.
- Rangos de fechas: `?desde=AAAA-MM-DD&hasta=AAAA-MM-DD`, ambos incluidos, en hora de Colombia.
- El usuario de cada operación sale de la sesión, nunca del cuerpo.

### Endpoints

**A** = Administrador, **V** = Vendedor.

| Método y ruta | Rol | Notas |
|---|---|---|
| `GET /api/auth/antiforgery` | público | Entrega el token CSRF |
| `POST /api/auth/login`, `/logout` | público / A V | |
| `GET /api/auth/yo` | A V | Usuario y rol |
| `PUT /api/auth/contrasena` | A V | Cambiar la propia; exige la actual |
| `GET, POST /api/usuarios`; `PUT /api/usuarios/{id}` | A | Incluye activar, desactivar y restablecer contraseña |
| `GET /api/categorias`, `/marcas` | A V | |
| `POST /api/categorias`, `/marcas`; `PUT .../{id}` | A | |
| `GET /api/productos`, `/productos/{id}` | A V | Busca por nombre o código de barras; incluye existencias; sin costos para V |
| `POST /api/productos`; `PUT /api/productos/{id}` | A | Incluye activar y desactivar |
| `GET /api/productos/{id}/lotes` | A V | Sin costo para V |
| `GET, POST /api/proveedores`; `PUT .../{id}` | A | |
| `GET, POST /api/compras`; `GET .../{id}` | A | Filtros: proveedor, producto, fechas; muestra el costo pagado |
| `POST /api/compras/{id}/anulacion` | A | Exige `motivo` |
| `PATCH /api/detalles-compra/{id}/costo` | A | Exige `motivo` |
| `PATCH /api/lotes/{id}` | A | Costo, código y vencimiento; exige `motivo` |
| `POST /api/inventario/inicial` | A | Crea lote sin compra |
| `POST /api/inventario/ajustes` | A | Sobre un lote, o lote nuevo con `error_registro` |
| `GET /api/inventario/movimientos` | A | Filtros: producto, lote, tipo, fechas |
| `GET /api/inventario/alertas` | A V | Stock bajo y vencimientos |
| `GET /api/caja/actual` | A V | Sesión abierta, esperado y movimientos |
| `POST /api/caja/apertura` | A V | `montoBase` |
| `POST /api/caja/movimientos` | A V | Solo `ingreso` o `retiro`, con `motivo` |
| `POST /api/caja/cierre` | A V | Quien abrió o A; `efectivoContado` |
| `GET /api/caja/sesiones` | A | Cierres y diferencias |
| `POST /api/ventas`; `GET /api/ventas`, `/ventas/{id}` | A V | V ve solo las ventas de la caja abierta, en lista y detalle |
| `POST /api/ventas/{id}/anulacion` | A | Exige `motivo` |
| `GET, POST /api/categorias-gasto`; `PUT .../{id}` | A | |
| `GET, POST /api/gastos` | A | |
| `POST /api/gastos/{id}/anulacion` | A | Exige `motivo` |
| `GET /api/sistema/respaldo` | A | Fecha del último respaldo |
| `GET /api/historial` | A | Filtros: tabla, registro, fechas |
| `GET /api/reportes/{ventas, productos, categorias, inventario, ganancia, ajustes, gastos}` | A | Por vencer usa `/inventario/alertas`; cierres, `/caja/sesiones` |

### Contrato de la venta

```json
POST /api/ventas
{
  "medioPago": "efectivo",
  "referenciaPago": null,
  "totalEsperado": 30000,
  "renglones": [ { "productoId": 12, "cantidad": 2, "loteId": null } ]
}
```

- El precio sale del catálogo. Si el total calculado difiere de `totalEsperado` (cambió un precio), responde 409 y no guarda nada.
- Sin `loteId`, el servidor reparte por vencimiento más próximo; los lotes sin vencimiento van al final y los empates se resuelven por `id`. Con `loteId`, el vendedor elige el lote que tiene en la mano. Un reparto entre dos lotes genera dos renglones.

### Compras y gastos

El cuerpo incluye `pagadoDesdeCaja` (solo válido con `efectivo`). Si es `true`, exige caja abierta y saldo suficiente y crea el movimiento de caja. El dato no se guarda aparte: lo indica la existencia del movimiento.

`fecha` (`AAAA-MM-DD`) es opcional y por defecto es hoy. Si es hoy se guarda la hora actual; si es anterior, las 12:00 de Colombia. No puede ser futura, y si `pagadoDesdeCaja` es `true` debe ser de hoy. Las ventas siempre usan la hora del servidor, igual que los movimientos de inventario y de caja.

## 7. Componentes

| Módulo | Responsabilidad | PRD |
|---|---|---|
| `Usuarios` | Sesión, usuarios y permisos | F01 |
| `Catalogo` | Productos, categorías, marcas, proveedores | F02 a F04 |
| `Compras` | Compras, anulación y corrección de costo | F05, F14 |
| `Inventario` | Lotes, inicial, ajustes, movimientos, alertas | F06, F08 a F10 |
| `Ventas` | Ventas y anulación | F07 |
| `Caja` | Apertura, movimientos, cierre | F12 |
| `Gastos` | Categorías, gastos, anulación | F13 |
| `Reportes` | Consultas de solo lectura | F11 |
| `Comun` | Sesión, errores, idempotencia, historial, reloj de Colombia | F14, F15 |

`Inventario` es el único que cambia saldos de lotes y `Caja` el único que crea movimientos de caja. `Ventas`, `Compras` y `Gastos` llaman a esas operaciones dentro de su propia transacción.

## 8. Flujos principales

### Regla de transacciones

Aislamiento `READ COMMITTED` con bloqueos explícitos. Toda escritura de inventario o dinero es **una sola transacción** y bloquea siempre en este orden (omite lo que no use):

1. Si la operación lleva `Idempotency-Key`, insertar `operacion_procesada`. Si la clave ya existe, responder 409.
2. Sesión de caja abierta: `FOR UPDATE`.
3. Documento (`compra`, `venta`, `gasto`): `FOR UPDATE`.
4. Proveedor y productos: `FOR SHARE`, en orden de `id`.
5. Lotes: `FOR UPDATE`, en orden de `id`, en una sola consulta.

Las validaciones se hacen **después** de bloquear, con los datos releídos.

### Registrar venta

```mermaid
sequenceDiagram
    participant N as Navegador
    participant A as API
    participant D as PostgreSQL
    N->>A: POST /api/ventas
    A->>D: BEGIN, registrar clave
    A->>D: Bloquear caja, productos y lotes
    A->>A: Validar activo, saldo, vencimiento y total
    A->>D: Venta, renglones, movimientos y saldos
    opt Efectivo y total mayor que 0
        A->>D: Movimiento de caja
    end
    A->>D: COMMIT
    A-->>N: 201 con la venta
```

### Demás operaciones

| Operación | Validaciones | Escribe |
|---|---|---|
| Compra | Proveedor y productos activos; al menos un renglón; caja si sale de ella | Compra, renglones, un lote por renglón, movimientos `compra`, caja |
| Anular compra | No anulada; lotes sin ventas (aun anuladas) ni ajustes | Datos de anulación, `anulacion_compra`, saldo 0, contrario en caja |
| Anular venta | No anulada | Datos de anulación, `anulacion_venta`, saldos, contrario en caja |
| Gasto | Valor mayor que 0; caja si sale de ella | Gasto, caja |
| Anular gasto | No anulado | Datos de anulación, contrario en caja |
| Ajuste | Motivo y signo válidos; saldo no negativo; lote no de compra anulada | Movimiento `ajuste`, saldo |
| Corregir costo por caja | Compra vigente; motivo | `costo_caja`, `costo_unitario` del lote, dos filas de historial |
| Corregir lote | Lote no de compra anulada; motivo | Lote, historial |
| Cierre | Quien abrió o A | Esperado (suma bajo bloqueo), contado, usuario, hora |

**Reglas comunes**

- El movimiento de caja contrario usa el monto del **movimiento original**, no un total recalculado. Solo se crea si el original existe, y entonces exige caja abierta.
- Ninguna operación puede dejar el efectivo esperado negativo.
- **Total cero:** una venta o compra con total 0 no genera movimiento de caja (el esquema exige montos distintos de 0).
- Corregir un costo nunca toca la caja. Corregir `costo_caja` reemplaza cualquier corrección anterior hecha directamente al costo del lote.
- Desactivar o cambiar el rol de un administrador bloquea antes (`FOR UPDATE`) las filas de administradores activos.

### Consultas calculadas

Las fórmulas son las del MER, sección 5. Además:

- **Stock bajo:** producto activo con existencias no vencidas **menores o iguales** a `stock_minimo`.
- **Vencimientos:** lotes con saldo mayor que 0. Vencido: fecha anterior a hoy. Urgente: de 0 a 90 días. Preventivo: de 91 a 180.
- **Reportes:** ventas y gastos anulados no cuentan en ninguna fecha. Ventas por categoría usa la categoría actual del producto.

## 9. Arquitectura del frontend

```
web/src/
  app/          arranque, rutas, proveedores, plantilla
  features/     una carpeta por módulo: pantallas, componentes, llamadas
  components/ui componentes de shadcn/ui
  lib/          cliente HTTP, formato de dinero y fechas
```

| Ruta | Rol |
|---|---|
| `/ingresar` | público |
| `/` (alertas y estado de caja) | A V |
| `/ventas/nueva`, `/ventas`, `/caja`, `/productos` | A V |
| `/compras`, `/inventario`, `/proveedores`, `/gastos`, `/reportes`, `/usuarios`, `/catalogo`, `/historial` | A |
| `/mi-cuenta` | A V |

- **Estado:** datos del servidor en TanStack Query (incluida la sesión); formularios en React Hook Form; el carrito es estado local de la pantalla de venta. No hay almacén global.
- **Cliente HTTP:** una función sobre `fetch` que agrega CSRF e `Idempotency-Key`, traduce los errores y ante un 401 vuelve a `/ingresar`.
- **Permisos:** ocultar rutas es comodidad; la autorización real está en la API.
- **Mutaciones:** sin reintento automático y sin actualización optimista. El botón se deshabilita mientras se envía.
- **Confirmaciones:** precio o costo en cero y cierre de caja. Aviso si una compra trae un lote vencido. El cierre muestra contado, esperado y diferencia antes de confirmar.
- **Venta:** se puede operar solo con teclado; el lector de código de barras escribe en el buscador y Enter agrega el producto.
- **Accesibilidad:** etiquetas en todos los campos, foco visible, errores junto al campo y las alertas no dependen solo del color.
- **Formato:** es-CO y pesos colombianos. Solo interfaz en español y tema claro.

## 10. Arquitectura del backend

```
src/Inventario.Api/
  Program.cs
  Features/<Modulo>/   endpoints, validadores, operaciones, DTOs
  Data/                DbContext, entidades, configuraciones
  Comun/               sesión, errores, idempotencia, historial, reloj
```

- Cada módulo expone un `MapXxx(this IEndpointRouteBuilder)`.
- Un endpoint valida, autoriza, llama a la operación y traduce el resultado. La lógica vive en la operación.
- Política por defecto: **usuario autenticado**. Cada endpoint de administrador declara la política `Administrador`.
- Las respuestas para el vendedor usan DTOs propios **sin campos de costo**. Nunca se devuelven entidades de EF.
- El vendedor ve en la caja el tipo y monto de todos los movimientos, pero no el proveedor ni los productos de una compra.
- El reloj se inyecta (`TimeProvider`) para probar vencimientos y cambios de día.

## 11. Estructura del proyecto

```
ProyectoInventario/
  PRD.md  MER.md  ARQUITECTURA.md
  DocumentosReferencia/
  db/          esquema.sql  pruebas.sql  cambios/
  src/Inventario.Api/
  tests/Inventario.Tests/
  web/
  scripts/     publicar, respaldar, restaurar
  Inventario.slnx
```

Un solo repositorio Git. No se suben secretos, respaldos, `bin/`, `obj/`, `node_modules/` ni `dist/`.

## 12. Flujo de desarrollo

**Requisitos:** .NET SDK 10, Node.js 24, PostgreSQL 18 (con `psql` en `C:\Program Files\PostgreSQL\18\bin`).

```powershell
createdb -U postgres inventario_naturista
psql -U postgres -d inventario_naturista -v ON_ERROR_STOP=1 -f db/esquema.sql
psql -U postgres -d inventario_naturista -v ON_ERROR_STOP=1 -f db/pruebas.sql
# aplicar en orden los scripts de db/cambios/
dotnet user-secrets set "ConnectionStrings:Inventario" "<cadena>" --project src/Inventario.Api
dotnet run --project src/Inventario.Api -- crear-admin
dotnet run --project src/Inventario.Api
npm --prefix web ci
npm --prefix web run dev
```

- En desarrollo, Vite reenvía `/api` a la aplicación; el navegador ve un solo origen.
- `crear-admin` pide nombre, usuario y contraseña por consola y solo funciona si no hay un administrador activo.

**Variables de configuración**

| Clave | Uso |
|---|---|
| `ConnectionStrings:Inventario` | Conexión con el rol `inventario_app` |
| `Respaldo:ArchivoMarca` | Archivo donde el script de respaldo anota la fecha |
| `DataProtection:RutaClaves` | Carpeta de las claves de la cookie, fuera de la de publicación |
| `Kestrel:Endpoints` | Dirección y certificado |

## 13. Orden de construcción

| Etapa | Entrega | Se da por terminada cuando |
|---|---|---|
| 1 | Base, mapeo, `db/cambios`, sesión, roles, errores | Un administrador y un vendedor entran y cada tabla se lee y escribe |
| 2 | Usuarios, catálogo, proveedores, historial | Permisos e historial probados |
| 3 | Caja, inventario inicial, compras, lotes | El ejemplo de cajas del PRD da 36 unidades a $10.000, pagado desde la caja |
| 4 | Ventas | Pasa la prueba de dos ventas simultáneas |
| 5 | Anulaciones, ajustes, correcciones | Cada regla de la sección 8 tiene prueba |
| 6 | Gastos y alertas | Cortes de 0, 90 y 180 días probados |
| 7 | Reportes | La ganancia coincide con un caso calculado a mano |
| 8 | Instalación y respaldos | Se restauró un respaldo en otra base |

## 14. Despliegue

### Etapa 1: PC de la tienda (Windows)

- `npm run build` genera el frontend, que se copia a `wwwroot`; luego `dotnet publish -c Release -r win-x64 --self-contained`.
- La aplicación corre como **servicio de Windows** con arranque automático, con una cuenta sin privilegios de administrador. El script de instalación (ejecutado como administrador) registra el origen del Registro de eventos.
- Escucha solo en `https://localhost`, con un certificado autofirmado instalado como confiable en ese equipo.
- PostgreSQL escucha solo en `localhost`.
- El equipo debe tener la hora sincronizada y el disco cifrado si el sistema operativo lo permite.
- **Actualizar:** respaldo, detener el servicio, aplicar `db/cambios`, reemplazar archivos, iniciar, comprobar `/health/ready`. Si falla, volver a la versión anterior y restaurar el respaldo.

### Respaldos

- `pg_dump -Fc` diario con el Programador de tareas, y antes de cada actualización. La credencial va en `pgpass.conf`, no en el script.
- El respaldo no incluye los roles: al restaurar en otro equipo, primero se crea `inventario_app`.
- Se conservan 30 diarios y 12 mensuales.
- Una copia **cifrada fuera del equipo** (nube o disco externo): el respaldo contiene datos del negocio y hashes de contraseñas.
- La restauración se prueba antes de empezar a usar el sistema y luego cada tres meses.
- Pérdida máxima aceptada con este esquema: lo registrado desde el último respaldo.

### Etapa 2: nube

Migrar consiste en: restaurar el respaldo en PostgreSQL administrado, publicar la misma aplicación en un servidor, configurar dominio con certificado válido, conexión a la base cifrada, secretos en el gestor del proveedor, claves de protección persistentes y respaldos automáticos. **Sin internet no se podrá vender.** El proveedor se elige al migrar.

## 15. Seguridad y rendimiento

### Sesión

- Cookie `HttpOnly`, `Secure`, `SameSite=Strict`. No se usa JWT.
- Vence tras 60 minutos sin actividad: la cookie se renueva en cada petición (la expiración deslizante de ASP.NET por sí sola solo renueva pasada la mitad del plazo) y la interfaz no hace consultas periódicas automáticas. Vence además como máximo a las 12 horas (hora de entrada guardada en la cookie y comprobada en cada petición).
- En **cada petición** se comprueba en la base que el usuario siga activo, y el rol se toma de la base. La cookie lleva una huella del hash de la contraseña: si cambia, la sesión termina. Al cambiar la propia contraseña se emite una cookie nueva.
- Sin sesión: 401. Sin permiso: 403.

### Protecciones

| Riesgo | Medida |
|---|---|
| Fuerza bruta | 5 intentos por minuto por usuario (limitador dentro del login) y 20 por dirección (limitador de ASP.NET) |
| Revelar usuarios | Mismo mensaje para usuario inexistente, inactivo o contraseña errónea |
| Contraseñas | Mínimo 8 caracteres y máximo 72 bytes (límite de bcrypt) |
| CSRF | Antiforgery de ASP.NET, comprobado de forma explícita en toda petición que escribe (la validación automática de Minimal API solo cubre formularios) |
| Inyección SQL | Consultas parametrizadas; SQL manual solo con `FromSql` interpolado |
| XSS | React escapa por defecto; sin `dangerouslySetInnerHTML`; encabezado CSP restrictivo |
| Fuga de costos | DTOs distintos por rol, con pruebas |
| Secretos | Fuera del repositorio |

HSTS solo en la nube. No hay CORS porque todo es el mismo origen.

### Rendimiento

Objetivo: registrar una venta y buscar un producto en menos de 1 segundo en el PC de la tienda. Listas paginadas, consultas de lectura sin seguimiento (`AsNoTracking`) y los índices del esquema. Sin caché.

## 16. Estrategia de pruebas

| Nivel | Herramienta | Qué cubre |
|---|---|---|
| Esquema | `db/pruebas.sql` | Restricciones de la base |
| Unidad | xUnit | Cálculos, redondeo, reparto por vencimiento, fechas |
| Integración | xUnit + PostgreSQL real | Endpoints, permisos, transacciones |
| Frontend | Vitest + Testing Library | Carrito, formularios, errores |
| Manual | Lista por funcionalidad del PRD | Venta completa, lector de barras, cierre |

- Las pruebas de integración usan una base propia, creada con `esquema.sql` y `db/cambios`; nunca la de la tienda.
- **Obligatorias:** dos ventas simultáneas de las últimas unidades; dos anulaciones simultáneas; repetir una `Idempotency-Key`; retiro mayor que el efectivo; venta del día de vencimiento y del siguiente; venta en efectivo de total 0; vendedor contra cada endpoint de administrador y sin costos en sus respuestas; restaurar un respaldo.
- Cada corrección de un error incluye una prueba que fallaba antes.
- No se fija un porcentaje de cobertura: cada validación del PRD, sección 6, debe tener al menos una prueba.

## 17. Estándares de código

| Elemento | Convención |
|---|---|
| Base de datos | `snake_case`, singular (como el MER) |
| C# | `PascalCase`; variables `camelCase`; métodos asíncronos terminan en `Async` |
| TypeScript | Componentes `PascalCase`; funciones `camelCase`; archivos `kebab-case` |
| Idioma | Dominio en español sin tildes ni ñ (`Contrasena`); términos técnicos en inglés |
| JSON y rutas | `camelCase`; rutas `kebab-case`, colecciones en plural |

- Referencias nulas activadas y advertencias como errores en C#; `strict` en TypeScript, sin `any`.
- `decimal` para dinero, nunca `double`. `DateTimeOffset`, nunca `DateTime`.
- `CancellationToken` en toda operación con la base.
- Formato con `dotnet format` y Prettier; ESLint en el frontend.

## 18. Manejo de errores

Todas las respuestas de error usan **Problem Details** (RFC 9457), con un campo `codigo` estable y, en validaciones, `errors` por campo.

```json
{ "status": 409, "title": "No hay unidades suficientes",
  "codigo": "saldo_insuficiente", "traceId": "..." }
```

| Estado | Cuándo | Ejemplos de `codigo` |
|---|---|---|
| 400 | Datos mal formados | `validacion` |
| 401 / 403 | Sin sesión / sin permiso | `sin_sesion`, `sin_permiso` |
| 404 | No existe | `no_encontrado` |
| 409 | Choca con el estado actual | `saldo_insuficiente`, `lote_vencido`, `precio_cambiado`, `caja_cerrada`, `efectivo_insuficiente`, `ya_anulado`, `duplicado`, `operacion_repetida`, `registro_modificado` |
| 429 | Demasiados intentos | `demasiados_intentos` |
| 500 | Error no previsto | `error_interno` |

- Un único manejador global. Las violaciones conocidas de la base se traducen por **nombre de restricción**.
- No se exponen trazas, SQL ni nombres internos.
- Un fallo deshace toda la transacción. Un interbloqueo devuelve 409 para que el usuario reintente.
- En pantalla: mensaje en español, sin perder lo digitado.

## 19. Monitoreo y observabilidad

- `ILogger` integrado: consola en desarrollo y Registro de eventos de Windows en la tienda.
- Se registran errores, accesos fallidos, anulaciones y cierres, con `traceId`. Nunca contraseñas, cookies ni cadenas de conexión.
- La bitácora del negocio son los movimientos y `historial_cambio`, no los registros técnicos.
- `/health/live` (la aplicación responde) y `/health/ready` (además, la base).
- La pantalla de inicio avisa al administrador si el último respaldo tiene más de 48 horas. El script de respaldo deja la marca de fecha que la aplicación lee.

## 20. Validación e inconsistencias

| # | Hallazgo | Resolución aquí | Pendiente |
|---|---|---|---|
| 1 | El PRD permite precio o costo 0 y pide movimiento de caja para toda venta en efectivo; el esquema no admite montos 0 | Total 0 no genera movimiento | Ninguno: anotado en PRD y MER |
| 2 | Nada impide registrar dos veces la misma operación | Tabla `operacion_procesada` | Crear el script en la etapa 1 |
| 3 | El MER no define permisos de la base | `002_permisos.sql` | Crear el script en la etapa 1 |
| 4 | El vendedor no debe ver costos, pero la caja muestra lo pagado por compras | Ve tipo y monto, sin detalle | Ninguno: confirmado |
| 5 | El PRD no dice si un gasto o compra admite fecha anterior | Sí, salvo si sale de la caja | Ninguno: confirmado |
| 6 | El PRD no define duración de sesión, largo de contraseña ni cambio de contraseña propia | Sección 15 | Ninguno: confirmado |
| 7 | El PRD no dice qué ventas anteriores puede consultar el vendedor | Solo las de la caja abierta | Ninguno: confirmado |

**Sin verificar todavía:** el mapeo de EF Core sobre el esquema, la compatibilidad entre las versiones de la sección 3 y los scripts de `db/cambios`, que se crean en la etapa 1.
