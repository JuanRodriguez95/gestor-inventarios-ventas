-- Pruebas de las reglas del esquema. No dejan datos: todo se revierte al final.
--   psql -U postgres -d inventario_naturista -v ON_ERROR_STOP=1 -f db/pruebas.sql
-- Usa identificadores negativos para no chocar con datos reales.
-- La sesión de caja de prueba exige que no haya una caja abierta en la base.

SET client_encoding = 'UTF8';

BEGIN;

-- Ejecuta una sentencia que DEBE fallar por la restricción indicada.
CREATE FUNCTION pg_temp.rechaza(sentencia text, restriccion text) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE obtenida text;
BEGIN
    BEGIN
        EXECUTE sentencia;
    EXCEPTION WHEN integrity_constraint_violation THEN
        GET STACKED DIAGNOSTICS obtenida = CONSTRAINT_NAME;
        IF obtenida <> restriccion THEN
            RAISE EXCEPTION 'Se esperaba %, falló por %: %', restriccion, obtenida, sentencia;
        END IF;
        RETURN;
    END;
    RAISE EXCEPTION 'Debió fallar por % y se aceptó: %', restriccion, sentencia;
END $$;

-- ---------------------------------------------------------------- Escenario válido

INSERT INTO usuario (id, nombre, nombre_usuario, contrasena_hash, rol) OVERRIDING SYSTEM VALUE
VALUES (-1, 'Prueba', 'Admin_Prueba', 'x', 'administrador');
INSERT INTO categoria (id, nombre) OVERRIDING SYSTEM VALUE VALUES (-1, 'Categoría prueba');
INSERT INTO producto (id, categoria_id, nombre, presentacion, precio_venta, stock_minimo)
OVERRIDING SYSTEM VALUE VALUES (-1, -1, 'Miel', '250 g', 15000, 5), (-2, -1, 'Miel', '500 g', 28000, 5);
INSERT INTO proveedor (id, nombre) OVERRIDING SYSTEM VALUE VALUES (-1, 'Proveedor prueba');
INSERT INTO categoria_gasto (id, nombre) OVERRIDING SYSTEM VALUE VALUES (-1, 'Gasto prueba');
INSERT INTO sesion_caja (id, usuario_apertura_id, monto_base) OVERRIDING SYSTEM VALUE VALUES (-1, -1, 100000);

-- Compra en efectivo: 3 cajas de 12 a 120.000
INSERT INTO compra (id, proveedor_id, usuario_id, numero_documento, medio_pago)
OVERRIDING SYSTEM VALUE VALUES (-1, -1, -1, 'F-1', 'efectivo');
INSERT INTO detalle_compra (id, compra_id, producto_id, cantidad_cajas, unidades_por_caja, costo_caja)
OVERRIDING SYSTEM VALUE VALUES (-1, -1, -1, 3, 12, 120000);
INSERT INTO lote (id, producto_id, detalle_compra_id, costo_unitario, cantidad_disponible)
OVERRIDING SYSTEM VALUE VALUES (-1, -1, -1, 10000, 36);
INSERT INTO movimiento_inventario (lote_id, usuario_id, tipo, cantidad) VALUES (-1, -1, 'compra', 36);
INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, compra_id, tipo, monto)
VALUES (-1, -1, -1, 'compra', -360000);

-- Inventario inicial
INSERT INTO lote (id, producto_id, costo_unitario, cantidad_disponible)
OVERRIDING SYSTEM VALUE VALUES (-2, -1, 9000, 4);
INSERT INTO movimiento_inventario (lote_id, usuario_id, tipo, cantidad) VALUES (-2, -1, 'inicial', 4);

-- Venta que toma de dos lotes, y luego se anula
INSERT INTO venta (id, sesion_caja_id, usuario_id, medio_pago) OVERRIDING SYSTEM VALUE
VALUES (-1, -1, -1, 'efectivo');
INSERT INTO detalle_venta (id, venta_id, lote_id, cantidad, precio_unitario) OVERRIDING SYSTEM VALUE
VALUES (-1, -1, -2, 4, 15000), (-2, -1, -1, 2, 15000);
INSERT INTO movimiento_inventario (lote_id, usuario_id, detalle_venta_id, tipo, cantidad)
VALUES (-2, -1, -1, 'venta', -4), (-1, -1, -2, 'venta', -2);
UPDATE lote SET cantidad_disponible = 0 WHERE id = -2;
UPDATE lote SET cantidad_disponible = 34 WHERE id = -1;
INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, venta_id, tipo, monto)
VALUES (-1, -1, -1, 'venta', 90000);

UPDATE venta SET anulado_en = now(), anulado_por_id = -1, motivo_anulacion = 'error' WHERE id = -1;
INSERT INTO movimiento_inventario (lote_id, usuario_id, detalle_venta_id, tipo, cantidad)
VALUES (-2, -1, -1, 'anulacion_venta', 4), (-1, -1, -2, 'anulacion_venta', 2);
UPDATE lote SET cantidad_disponible = 4 WHERE id = -2;
UPDATE lote SET cantidad_disponible = 36 WHERE id = -1;
INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, venta_id, tipo, monto)
VALUES (-1, -1, -1, 'anulacion_venta', -90000);

-- Ajuste, retiro y corrección de costo
INSERT INTO movimiento_inventario (lote_id, usuario_id, tipo, cantidad, motivo)
VALUES (-1, -1, 'ajuste', -1, 'danado');
UPDATE lote SET cantidad_disponible = 35 WHERE id = -1;
INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, tipo, monto, motivo)
VALUES (-1, -1, 'retiro', -20000, 'retiro del dueño');
UPDATE lote SET costo_unitario = 9500 WHERE id = -1;
INSERT INTO historial_cambio (usuario_id, tabla, registro_id, campo, valor_anterior, valor_nuevo, motivo)
VALUES (-1, 'lote', -1, 'costo_unitario', '10000', '9500', 'mal digitado');

DO $$
BEGIN
    ASSERT (SELECT bool_and(l.cantidad_disponible = s.total)
              FROM lote l
              JOIN (SELECT lote_id, sum(cantidad) AS total FROM movimiento_inventario GROUP BY lote_id) s
                ON s.lote_id = l.id
             WHERE l.id < 0), 'el saldo de cada lote debe ser la suma de sus movimientos';
    ASSERT (SELECT c.monto_base + sum(m.monto)
              FROM sesion_caja c JOIN movimiento_caja m ON m.sesion_caja_id = c.id
             WHERE c.id = -1 GROUP BY c.id) = -280000, 'efectivo esperado';
END $$;

-- ---------------------------------------------------------------- Lo que se debe rechazar

-- Renglón sin movimientos, del lote -2
INSERT INTO detalle_venta (id, venta_id, lote_id, cantidad, precio_unitario) OVERRIDING SYSTEM VALUE
VALUES (-3, -1, -2, 1, 15000);

SELECT pg_temp.rechaza(sentencia, restriccion) FROM (VALUES
    ($q$INSERT INTO usuario (nombre, nombre_usuario, contrasena_hash, rol) VALUES ('a', 'ADMIN_PRUEBA', 'x', 'vendedor')$q$,
     'usuario_nombre_usuario_unico'),
    ($q$UPDATE lote SET cantidad_disponible = -1 WHERE id = -1$q$,
     'lote_saldo_no_negativo'),
    ($q$UPDATE lote SET producto_id = -2 WHERE id = -1$q$,
     'lote_mismo_producto_que_compra'),
    ($q$INSERT INTO movimiento_inventario (lote_id, usuario_id, detalle_venta_id, tipo, cantidad) VALUES (-1, -1, -3, 'venta', -1)$q$,
     'movimiento_inventario_mismo_lote_que_venta'),
    ($q$INSERT INTO movimiento_inventario (lote_id, usuario_id, tipo, cantidad) VALUES (-1, -1, 'compra', 1)$q$,
     'movimiento_inventario_uno_por_lote'),
    ($q$INSERT INTO movimiento_inventario (lote_id, usuario_id, tipo, cantidad) VALUES (-1, -1, 'ajuste', -1)$q$,
     'movimiento_inventario_coherente'),
    ($q$INSERT INTO movimiento_inventario (lote_id, usuario_id, tipo, cantidad, motivo) VALUES (-1, -1, 'ajuste', 1, 'vencido')$q$,
     'movimiento_inventario_coherente'),
    ($q$INSERT INTO sesion_caja (usuario_apertura_id, monto_base) VALUES (-1, 0)$q$,
     'sesion_caja_una_abierta'),
    ($q$UPDATE sesion_caja SET cerrada_en = now() WHERE id = -1$q$,
     'sesion_caja_cierre_completo'),
    ($q$UPDATE venta SET motivo_anulacion = NULL WHERE id = -1$q$,
     'venta_anulacion_completa'),
    ($q$INSERT INTO compra (proveedor_id, usuario_id, numero_documento, medio_pago) VALUES (-1, -1, 'F-1', 'tarjeta')$q$,
     'compra_documento_vigente_unico'),
    ($q$INSERT INTO gasto (categoria_gasto_id, usuario_id, valor, medio_pago) VALUES (-1, -1, 0, 'efectivo')$q$,
     'gasto_valor_positivo'),
    ($q$INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, venta_id, tipo, monto) VALUES (-1, -1, -1, 'venta', 90000)$q$,
     'movimiento_caja_uno_por_venta'),
    ($q$INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, tipo, monto) VALUES (-1, -1, 'ingreso', 1000)$q$,
     'movimiento_caja_coherente'),
    ($q$INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, tipo, monto, motivo) VALUES (-1, -1, 'retiro', 1000, 'x')$q$,
     'movimiento_caja_coherente'),
    ($q$INSERT INTO historial_cambio (usuario_id, tabla, registro_id, campo, motivo) VALUES (-1, 'lote', -1, 'cantidad_disponible', 'x')$q$,
     'historial_campo_corregible'),
    ($q$INSERT INTO historial_cambio (usuario_id, tabla, registro_id, campo) VALUES (-1, 'lote', -1, 'codigo_lote')$q$,
     'historial_motivo_obligatorio'),
    ($q$DELETE FROM producto WHERE id = -1$q$,
     'detalle_compra_producto_id_fkey')
) AS casos (sentencia, restriccion);

-- ---------------------------------------------------------------- Gastos y cierre de caja

INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, tipo, monto, motivo)
VALUES (-1, -1, 'ingreso', 400000, 'aporte del dueño');

-- Gasto -1 se anula; gasto -2 queda vigente
INSERT INTO gasto (id, categoria_gasto_id, usuario_id, valor, medio_pago) OVERRIDING SYSTEM VALUE
VALUES (-1, -1, -1, 50000, 'efectivo'), (-2, -1, -1, 30000, 'efectivo');
INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, gasto_id, tipo, monto)
VALUES (-1, -1, -1, 'gasto', -50000), (-1, -1, -2, 'gasto', -30000);
UPDATE gasto SET anulado_en = now(), anulado_por_id = -1, motivo_anulacion = 'error' WHERE id = -1;
INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, gasto_id, tipo, monto)
VALUES (-1, -1, -1, 'anulacion_gasto', 50000);

SELECT pg_temp.rechaza(sentencia, restriccion) FROM (VALUES
    ($q$INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, gasto_id, tipo, monto) VALUES (-1, -1, -2, 'gasto', -30000)$q$,
     'movimiento_caja_uno_por_gasto'),
    ($q$INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, compra_id, tipo, monto) VALUES (-1, -1, -1, 'compra', -360000)$q$,
     'movimiento_caja_uno_por_compra')
) AS casos (sentencia, restriccion);

-- Cierre: el efectivo esperado sale de los movimientos y faltan 1.000
UPDATE sesion_caja c
   SET usuario_cierre_id = -1, cerrada_en = now(), efectivo_contado = 89000,
       efectivo_esperado = c.monto_base
           + (SELECT sum(monto) FROM movimiento_caja WHERE sesion_caja_id = c.id)
 WHERE c.id = -1;

DO $$
BEGIN
    ASSERT (SELECT efectivo_esperado = 90000 AND efectivo_contado - efectivo_esperado = -1000
              FROM sesion_caja WHERE id = -1), 'cierre de caja';
END $$;

-- Con la anterior cerrada, se puede abrir otra
INSERT INTO sesion_caja (id, usuario_apertura_id, monto_base) OVERRIDING SYSTEM VALUE VALUES (-2, -1, 89000);

-- ---------------------------------------------------------------- Valores permitidos

-- Un cambio de contraseña se registra sin valores
INSERT INTO historial_cambio (usuario_id, tabla, registro_id, campo) VALUES (-1, 'usuario', -1, 'contrasena_hash');

SELECT pg_temp.rechaza(sentencia, restriccion) FROM (VALUES
    ($q$UPDATE usuario SET rol = 'cajero' WHERE id = -1$q$, 'usuario_rol_valido'),
    ($q$UPDATE compra SET medio_pago = 'cheque' WHERE id = -1$q$, 'compra_medio_pago_valido'),
    ($q$UPDATE venta SET medio_pago = 'cheque' WHERE id = -1$q$, 'venta_medio_pago_valido'),
    ($q$UPDATE gasto SET medio_pago = 'cheque' WHERE id = -2$q$, 'gasto_medio_pago_valido'),
    ($q$UPDATE producto SET precio_venta = -1 WHERE id = -1$q$, 'producto_precio_no_negativo'),
    ($q$UPDATE producto SET tarifa_iva = -1 WHERE id = -1$q$, 'producto_iva_no_negativo'),
    ($q$UPDATE producto SET stock_minimo = -1 WHERE id = -1$q$, 'producto_stock_no_negativo'),
    ($q$UPDATE detalle_venta SET precio_unitario = -1 WHERE id = -1$q$, 'detalle_venta_precio_no_negativo'),
    ($q$UPDATE detalle_compra SET costo_caja = -1 WHERE id = -1$q$, 'detalle_compra_costo_no_negativo'),
    ($q$UPDATE lote SET costo_unitario = -1 WHERE id = -1$q$, 'lote_costo_no_negativo'),
    ($q$UPDATE sesion_caja SET monto_base = -1 WHERE id = -2$q$, 'sesion_caja_base_no_negativa'),
    ($q$UPDATE sesion_caja SET efectivo_contado = -1 WHERE id = -1$q$, 'sesion_caja_contado_no_negativo'),
    ($q$UPDATE detalle_compra SET cantidad_cajas = 0 WHERE id = -1$q$, 'detalle_compra_cajas_positivas'),
    ($q$UPDATE detalle_compra SET unidades_por_caja = 0 WHERE id = -1$q$, 'detalle_compra_unidades_positivas'),
    ($q$UPDATE detalle_venta SET cantidad = 0 WHERE id = -1$q$, 'detalle_venta_cantidad_positiva'),
    ($q$INSERT INTO historial_cambio (usuario_id, tabla, registro_id, campo, valor_nuevo) VALUES (-1, 'usuario', -1, 'contrasena_hash', 'secreto')$q$,
     'historial_sin_contrasenas')
) AS casos (sentencia, restriccion);

-- ---------------------------------------------------------------- NaN, textos vacíos y nombres repetidos

SELECT pg_temp.rechaza(sentencia, restriccion) FROM (VALUES
    ($q$UPDATE producto SET precio_venta = 'NaN' WHERE id = -1$q$, 'dinero_no_nan'),
    ($q$UPDATE lote SET costo_unitario = 'NaN' WHERE id = -1$q$, 'costo_no_nan'),
    ($q$UPDATE producto SET tarifa_iva = 'NaN' WHERE id = -1$q$, 'porcentaje_no_nan'),
    ($q$UPDATE producto SET nombre = '' WHERE id = -1$q$, 'texto_no_vacio'),
    ($q$UPDATE venta SET motivo_anulacion = '   ' WHERE id = -1$q$, 'texto_no_vacio'),
    ($q$INSERT INTO movimiento_caja (sesion_caja_id, usuario_id, tipo, monto, motivo) VALUES (-2, -1, 'ingreso', 1, E'\t\n')$q$, 'texto_no_vacio'),
    ($q$INSERT INTO categoria (nombre) VALUES ('  CATEGORÍA   PRUEBA ')$q$, 'categoria_nombre_unico'),
    ($q$INSERT INTO marca (nombre) VALUES ('Marca X'), ('marca  x')$q$, 'marca_nombre_unico'),
    ($q$INSERT INTO categoria_gasto (nombre) VALUES ('GASTO PRUEBA')$q$, 'categoria_gasto_nombre_unico')
) AS casos (sentencia, restriccion);

ROLLBACK;

\echo 'PRUEBAS OK'
