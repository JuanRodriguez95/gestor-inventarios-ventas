-- Esquema de la base de datos del inventario (ver MER.md).
-- Se ejecuta una sola vez sobre una base vacía:
--   createdb -U postgres inventario_naturista
--   psql -U postgres -d inventario_naturista -v ON_ERROR_STOP=1 -f db/esquema.sql
--
-- Las reglas de MER.md, sección 6, "En la aplicación" NO se garantizan aquí.

SET client_encoding = 'UTF8';

BEGIN;

-- ---------------------------------------------------------------- Tipos propios
-- PostgreSQL admite 'NaN' en numeric y lo considera mayor que cualquier número.
CREATE DOMAIN dinero     AS numeric(14,2) CONSTRAINT dinero_no_nan     CHECK (VALUE <> 'NaN');
CREATE DOMAIN costo      AS numeric(14,4) CONSTRAINT costo_no_nan      CHECK (VALUE <> 'NaN');
CREATE DOMAIN porcentaje AS numeric(5,2)  CONSTRAINT porcentaje_no_nan CHECK (VALUE <> 'NaN');
-- Texto que, si se escribe, debe tener algo distinto de espacios.
CREATE DOMAIN texto      AS text          CONSTRAINT texto_no_vacio    CHECK (VALUE ~ '\S');

-- ---------------------------------------------------------------- Catálogo

CREATE TABLE usuario (
    id              bigint  GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre          texto    NOT NULL,
    nombre_usuario  texto    NOT NULL,
    contrasena_hash texto    NOT NULL,
    rol             text    NOT NULL,
    activo          boolean NOT NULL DEFAULT true,
    CONSTRAINT usuario_rol_valido CHECK (rol IN ('administrador', 'vendedor'))
);
CREATE UNIQUE INDEX usuario_nombre_usuario_unico ON usuario (lower(nombre_usuario));

CREATE TABLE categoria (
    id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre texto   NOT NULL
);
CREATE UNIQUE INDEX categoria_nombre_unico ON categoria (lower(btrim(regexp_replace(nombre, '\s+', ' ', 'g'))));

CREATE TABLE marca (
    id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre texto   NOT NULL
);
CREATE UNIQUE INDEX marca_nombre_unico ON marca (lower(btrim(regexp_replace(nombre, '\s+', ' ', 'g'))));

CREATE TABLE producto (
    id              bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    categoria_id    bigint        NOT NULL REFERENCES categoria ON DELETE RESTRICT,
    marca_id        bigint        REFERENCES marca ON DELETE RESTRICT,
    nombre          texto          NOT NULL,
    descripcion     text,
    presentacion    texto          NOT NULL,
    codigo_barras   text          UNIQUE,
    precio_venta    dinero NOT NULL,
    tarifa_iva      porcentaje  NOT NULL DEFAULT 0,
    stock_minimo    integer       NOT NULL,
    registro_invima text,
    activo          boolean       NOT NULL DEFAULT true,
    CONSTRAINT producto_precio_no_negativo CHECK (precio_venta >= 0),
    CONSTRAINT producto_iva_no_negativo    CHECK (tarifa_iva >= 0),
    CONSTRAINT producto_stock_no_negativo  CHECK (stock_minimo >= 0)
);

CREATE TABLE proveedor (
    id                    bigint  GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre                texto    NOT NULL,
    identificacion_fiscal text    UNIQUE,
    telefono              text,
    correo                text,
    direccion             text,
    activo                boolean NOT NULL DEFAULT true
);

-- ---------------------------------------------------------------- Compras y lotes

CREATE TABLE compra (
    id               bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    proveedor_id     bigint      NOT NULL REFERENCES proveedor ON DELETE RESTRICT,
    usuario_id       bigint      NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    fecha            timestamptz NOT NULL DEFAULT now(),
    numero_documento text,
    medio_pago       text        NOT NULL,
    anulado_en       timestamptz,
    anulado_por_id   bigint      REFERENCES usuario ON DELETE RESTRICT,
    motivo_anulacion texto,
    CONSTRAINT compra_medio_pago_valido CHECK (medio_pago IN ('efectivo', 'tarjeta', 'transferencia')),
    CONSTRAINT compra_anulacion_completa CHECK (num_nulls(anulado_en, anulado_por_id, motivo_anulacion) IN (0, 3))
);
CREATE UNIQUE INDEX compra_documento_vigente_unico
    ON compra (proveedor_id, numero_documento) WHERE anulado_en IS NULL;

CREATE TABLE detalle_compra (
    id                bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    compra_id         bigint        NOT NULL REFERENCES compra ON DELETE RESTRICT,
    producto_id       bigint        NOT NULL REFERENCES producto ON DELETE RESTRICT,
    cantidad_cajas    integer       NOT NULL,
    unidades_por_caja integer       NOT NULL,
    costo_caja        dinero NOT NULL,
    CONSTRAINT detalle_compra_cajas_positivas    CHECK (cantidad_cajas > 0),
    CONSTRAINT detalle_compra_unidades_positivas CHECK (unidades_por_caja > 0),
    CONSTRAINT detalle_compra_costo_no_negativo  CHECK (costo_caja >= 0),
    UNIQUE (id, producto_id)  -- destino de la llave compuesta de lote
);

CREATE TABLE lote (
    id                  bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    producto_id         bigint        NOT NULL REFERENCES producto ON DELETE RESTRICT,
    detalle_compra_id   bigint        UNIQUE,
    codigo_lote         text,
    fecha_vencimiento   date,
    costo_unitario      costo NOT NULL,
    cantidad_disponible integer       NOT NULL,
    CONSTRAINT lote_costo_no_negativo CHECK (costo_unitario >= 0),
    CONSTRAINT lote_saldo_no_negativo CHECK (cantidad_disponible >= 0),
    CONSTRAINT lote_mismo_producto_que_compra
        FOREIGN KEY (detalle_compra_id, producto_id)
        REFERENCES detalle_compra (id, producto_id) ON DELETE RESTRICT
);

-- ---------------------------------------------------------------- Caja y ventas

CREATE TABLE sesion_caja (
    id                  bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_apertura_id bigint        NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    usuario_cierre_id   bigint        REFERENCES usuario ON DELETE RESTRICT,
    abierta_en          timestamptz   NOT NULL DEFAULT now(),
    cerrada_en          timestamptz,
    monto_base          dinero NOT NULL,
    efectivo_esperado   dinero,
    efectivo_contado    dinero,
    CONSTRAINT sesion_caja_base_no_negativa    CHECK (monto_base >= 0),
    CONSTRAINT sesion_caja_contado_no_negativo CHECK (efectivo_contado >= 0),
    CONSTRAINT sesion_caja_cierre_completo CHECK (
        num_nulls(usuario_cierre_id, cerrada_en, efectivo_esperado, efectivo_contado) IN (0, 4))
);
CREATE UNIQUE INDEX sesion_caja_una_abierta ON sesion_caja ((true)) WHERE cerrada_en IS NULL;

CREATE TABLE venta (
    id               bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sesion_caja_id   bigint      NOT NULL REFERENCES sesion_caja ON DELETE RESTRICT,
    usuario_id       bigint      NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    fecha            timestamptz NOT NULL DEFAULT now(),
    medio_pago       text        NOT NULL,
    referencia_pago  text,
    anulado_en       timestamptz,
    anulado_por_id   bigint      REFERENCES usuario ON DELETE RESTRICT,
    motivo_anulacion texto,
    CONSTRAINT venta_medio_pago_valido CHECK (medio_pago IN ('efectivo', 'tarjeta', 'transferencia')),
    CONSTRAINT venta_anulacion_completa CHECK (num_nulls(anulado_en, anulado_por_id, motivo_anulacion) IN (0, 3))
);

CREATE TABLE detalle_venta (
    id              bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    venta_id        bigint        NOT NULL REFERENCES venta ON DELETE RESTRICT,
    lote_id         bigint        NOT NULL REFERENCES lote ON DELETE RESTRICT,
    cantidad        integer       NOT NULL,
    precio_unitario dinero NOT NULL,
    CONSTRAINT detalle_venta_cantidad_positiva  CHECK (cantidad > 0),
    CONSTRAINT detalle_venta_precio_no_negativo CHECK (precio_unitario >= 0),
    UNIQUE (id, lote_id)  -- destino de la llave compuesta de movimiento_inventario
);

CREATE TABLE movimiento_inventario (
    id               bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    lote_id          bigint      NOT NULL REFERENCES lote ON DELETE RESTRICT,
    usuario_id       bigint      NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    detalle_venta_id bigint,
    tipo             text        NOT NULL,
    cantidad         integer     NOT NULL,
    motivo           texto,
    observacion      text,
    fecha            timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT movimiento_inventario_mismo_lote_que_venta
        FOREIGN KEY (detalle_venta_id, lote_id)
        REFERENCES detalle_venta (id, lote_id) ON DELETE RESTRICT,
    -- Signo, referencia y motivo según el tipo
    CONSTRAINT movimiento_inventario_coherente CHECK (
        CASE
            WHEN tipo IN ('inicial', 'compra')
                THEN cantidad > 0 AND detalle_venta_id IS NULL AND motivo IS NULL
            WHEN tipo = 'anulacion_compra'
                THEN cantidad < 0 AND detalle_venta_id IS NULL AND motivo IS NULL
            WHEN tipo = 'venta'
                THEN cantidad < 0 AND detalle_venta_id IS NOT NULL AND motivo IS NULL
            WHEN tipo = 'anulacion_venta'
                THEN cantidad > 0 AND detalle_venta_id IS NOT NULL AND motivo IS NULL
            WHEN tipo = 'ajuste'
                THEN detalle_venta_id IS NULL AND motivo IS NOT NULL AND cantidad <> 0
                     AND (motivo IN ('conteo', 'error_registro')
                          OR (motivo IN ('danado', 'vencido', 'perdido', 'consumo_interno') AND cantidad < 0))
            ELSE false
        END),
    CONSTRAINT movimiento_inventario_uno_por_venta UNIQUE (detalle_venta_id, tipo)
);
CREATE UNIQUE INDEX movimiento_inventario_uno_por_lote
    ON movimiento_inventario (lote_id, tipo) WHERE tipo IN ('inicial', 'compra', 'anulacion_compra');

-- ---------------------------------------------------------------- Gastos y movimientos de caja

CREATE TABLE categoria_gasto (
    id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre texto   NOT NULL
);
CREATE UNIQUE INDEX categoria_gasto_nombre_unico ON categoria_gasto (lower(btrim(regexp_replace(nombre, '\s+', ' ', 'g'))));

CREATE TABLE gasto (
    id                 bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    categoria_gasto_id bigint        NOT NULL REFERENCES categoria_gasto ON DELETE RESTRICT,
    usuario_id         bigint        NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    fecha              timestamptz   NOT NULL DEFAULT now(),
    valor              dinero NOT NULL,
    medio_pago         text          NOT NULL,
    numero_soporte     text,
    descripcion        text,
    anulado_en         timestamptz,
    anulado_por_id     bigint        REFERENCES usuario ON DELETE RESTRICT,
    motivo_anulacion   texto,
    CONSTRAINT gasto_valor_positivo CHECK (valor > 0),
    CONSTRAINT gasto_medio_pago_valido CHECK (medio_pago IN ('efectivo', 'tarjeta', 'transferencia')),
    CONSTRAINT gasto_anulacion_completa CHECK (num_nulls(anulado_en, anulado_por_id, motivo_anulacion) IN (0, 3))
);

CREATE TABLE movimiento_caja (
    id             bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sesion_caja_id bigint        NOT NULL REFERENCES sesion_caja ON DELETE RESTRICT,
    usuario_id     bigint        NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    venta_id       bigint        REFERENCES venta ON DELETE RESTRICT,
    compra_id      bigint        REFERENCES compra ON DELETE RESTRICT,
    gasto_id       bigint        REFERENCES gasto ON DELETE RESTRICT,
    tipo           text          NOT NULL,
    monto          dinero NOT NULL,
    motivo         texto,
    fecha          timestamptz   NOT NULL DEFAULT now(),
    -- Signo, referencia y motivo según el tipo
    CONSTRAINT movimiento_caja_coherente CHECK (
        num_nonnulls(venta_id, compra_id, gasto_id)
            = CASE WHEN tipo IN ('ingreso', 'retiro') THEN 0 ELSE 1 END
        AND (motivo IS NOT NULL) = (tipo IN ('ingreso', 'retiro'))
        AND CASE tipo
                WHEN 'venta'            THEN venta_id  IS NOT NULL AND monto > 0
                WHEN 'anulacion_venta'  THEN venta_id  IS NOT NULL AND monto < 0
                WHEN 'compra'           THEN compra_id IS NOT NULL AND monto < 0
                WHEN 'anulacion_compra' THEN compra_id IS NOT NULL AND monto > 0
                WHEN 'gasto'            THEN gasto_id  IS NOT NULL AND monto < 0
                WHEN 'anulacion_gasto'  THEN gasto_id  IS NOT NULL AND monto > 0
                WHEN 'ingreso'          THEN monto > 0
                WHEN 'retiro'           THEN monto < 0
                ELSE false
            END),
    CONSTRAINT movimiento_caja_uno_por_venta  UNIQUE (venta_id, tipo),
    CONSTRAINT movimiento_caja_uno_por_compra UNIQUE (compra_id, tipo),
    CONSTRAINT movimiento_caja_uno_por_gasto  UNIQUE (gasto_id, tipo)
);

-- ---------------------------------------------------------------- Historial

CREATE TABLE historial_cambio (
    id             bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id     bigint      NOT NULL REFERENCES usuario ON DELETE RESTRICT,
    tabla          text        NOT NULL,
    registro_id    bigint      NOT NULL,
    campo          texto        NOT NULL,
    valor_anterior text,
    valor_nuevo    text,
    motivo         texto,
    fecha          timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT historial_tabla_valida CHECK (tabla IN (
        'usuario', 'categoria', 'marca', 'producto', 'proveedor', 'categoria_gasto',
        'detalle_compra', 'lote')),
    CONSTRAINT historial_campo_corregible CHECK (
        CASE tabla
            WHEN 'detalle_compra' THEN campo = 'costo_caja'
            WHEN 'lote' THEN campo IN ('costo_unitario', 'codigo_lote', 'fecha_vencimiento')
            ELSE true
        END),
    CONSTRAINT historial_motivo_obligatorio CHECK (
        tabla NOT IN ('detalle_compra', 'lote') OR motivo IS NOT NULL),
    CONSTRAINT historial_sin_contrasenas CHECK (
        campo <> 'contrasena_hash' OR num_nonnulls(valor_anterior, valor_nuevo) = 0)
);

-- ---------------------------------------------------------------- Índices
-- Las llaves foráneas que faltan aquí ya quedan cubiertas por una restricción UNIQUE.

CREATE INDEX ON producto (categoria_id);
CREATE INDEX ON producto (marca_id);
CREATE INDEX ON compra (proveedor_id);
CREATE INDEX ON compra (usuario_id);
CREATE INDEX ON compra (anulado_por_id);
CREATE INDEX ON detalle_compra (compra_id);
CREATE INDEX ON detalle_compra (producto_id);
CREATE INDEX ON lote (producto_id, fecha_vencimiento);
CREATE INDEX ON sesion_caja (usuario_apertura_id);
CREATE INDEX ON sesion_caja (usuario_cierre_id);
CREATE INDEX ON venta (sesion_caja_id);
CREATE INDEX ON venta (usuario_id);
CREATE INDEX ON venta (anulado_por_id);
CREATE INDEX ON venta (fecha);
CREATE INDEX ON detalle_venta (venta_id);
CREATE INDEX ON detalle_venta (lote_id);
CREATE INDEX ON movimiento_inventario (lote_id);
CREATE INDEX ON movimiento_inventario (usuario_id);
CREATE INDEX ON gasto (categoria_gasto_id);
CREATE INDEX ON gasto (usuario_id);
CREATE INDEX ON gasto (anulado_por_id);
CREATE INDEX ON gasto (fecha);
CREATE INDEX ON movimiento_caja (sesion_caja_id);
CREATE INDEX ON movimiento_caja (usuario_id);
CREATE INDEX ON historial_cambio (usuario_id);
CREATE INDEX ON historial_cambio (tabla, registro_id);

COMMIT;
