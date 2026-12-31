-- ============================================================================
-- BASE DE DATOS: db_repuestos_automotrices
-- SCRIPT 2: FUNCIONES, PROCEDIMIENTOS ALMACENADOS Y TRIGGERS
-- Motor: PostgreSQL 17 (esquema public)
-- NOTA: Ejecutar después de 01_creacion_tablas_y_datos.sql
-- ============================================================================

SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;


-- --- FUNCIONES ALMACENADAS Y FUNCIONES DE TRIGGER ---

CREATE FUNCTION public.fn_sgc_calcular_saldo_pendiente(input_id_venta uuid) RETURNS numeric
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_estado VARCHAR(15);
    value_total_venta NUMERIC(10,2);
    value_total_pagado NUMERIC(10,2);
    value_saldo NUMERIC(10,2);
BEGIN
    IF input_id_venta IS NULL THEN
        RAISE EXCEPTION 'El identificador de la venta no puede ser nulo.';
    END IF;

    SELECT estado
    INTO value_estado
    FROM public.sgc_tbl_venta
    WHERE id_venta = input_id_venta;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La venta con id % no existe.', input_id_venta;
    END IF;

    IF value_estado = 'ANULADA' THEN
        RETURN 0.00;
    END IF;

    value_total_venta := public.fn_sgc_calcular_total_venta(input_id_venta);

    SELECT COALESCE(SUM(monto), 0.00)
    INTO value_total_pagado
    FROM public.sgc_tbl_pago
    WHERE id_venta = input_id_venta
      AND estado = 'CONFIRMADO';

    value_saldo := GREATEST(value_total_venta - value_total_pagado, 0.00);

    RETURN value_saldo;
END;
$$;

COMMENT ON FUNCTION public.fn_sgc_calcular_saldo_pendiente(input_id_venta uuid) IS 'Calcula el saldo pendiente de pago de una venta restando los pagos en estado CONFIRMADO al total de la venta.';

CREATE FUNCTION public.fn_sgc_calcular_total_compra(input_id_compra uuid) RETURNS numeric
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_total NUMERIC(10,2);
BEGIN
    IF input_id_compra IS NULL THEN
        RAISE EXCEPTION 'El identificador de la compra no puede ser nulo.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.sgc_tbl_compra
        WHERE id_compra = input_id_compra
    ) THEN
        RAISE EXCEPTION 'La compra con id % no existe.', input_id_compra;
    END IF;

    SELECT COALESCE(SUM(subtotal), 0.00)
    INTO value_total
    FROM public.sgc_tbl_detallecompra
    WHERE id_compra = input_id_compra;

    RETURN value_total;
END;
$$;

COMMENT ON FUNCTION public.fn_sgc_calcular_total_compra(input_id_compra uuid) IS 'Calcula el valor total de una compra sumando el subtotal de todos sus detalles.';

CREATE FUNCTION public.fn_sgc_calcular_total_venta(input_id_venta uuid) RETURNS numeric
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_total NUMERIC(10,2);
BEGIN
    IF input_id_venta IS NULL THEN
        RAISE EXCEPTION 'El identificador de la venta no puede ser nulo.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.sgc_tbl_venta
        WHERE id_venta = input_id_venta
    ) THEN
        RAISE EXCEPTION 'La venta con id % no existe.', input_id_venta;
    END IF;

    SELECT COALESCE(SUM(subtotal), 0.00)
    INTO value_total
    FROM public.sgc_tbl_detalleventa
    WHERE id_venta = input_id_venta;

    RETURN value_total;
END;
$$;

COMMENT ON FUNCTION public.fn_sgc_calcular_total_venta(input_id_venta uuid) IS 'Calcula el valor total de una venta sumando el subtotal de todos sus detalles.';

CREATE FUNCTION public.fn_sgc_consultar_stock_producto(input_id_producto uuid) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_stock INTEGER;
BEGIN
    IF input_id_producto IS NULL THEN
        RAISE EXCEPTION 'El identificador del producto no puede ser nulo.';
    END IF;

    SELECT stock
    INTO value_stock
    FROM public.sgc_tbl_producto
    WHERE id_producto = input_id_producto;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El producto con id % no existe.', input_id_producto;
    END IF;

    RETURN value_stock;
END;
$$;

COMMENT ON FUNCTION public.fn_sgc_consultar_stock_producto(input_id_producto uuid) IS 'Retorna la cantidad de unidades disponibles en inventario para un producto dado.';

CREATE FUNCTION public.fn_trg_sgc_compra_cambio_estado_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    rec RECORD;
    value_stock_actual INTEGER;
BEGIN
    IF OLD.estado IS DISTINCT FROM NEW.estado THEN
        IF OLD.estado <> 'COMPLETADA' AND NEW.estado = 'COMPLETADA' THEN
            FOR rec IN
                SELECT id_producto, cantidad
                FROM public.sgc_tbl_detallecompra
                WHERE id_compra = NEW.id_compra
            LOOP
                UPDATE public.sgc_tbl_producto
                SET stock = stock + rec.cantidad
                WHERE id_producto = rec.id_producto;
            END LOOP;

        ELSIF OLD.estado = 'COMPLETADA' AND NEW.estado <> 'COMPLETADA' THEN
            FOR rec IN
                SELECT id_producto, cantidad
                FROM public.sgc_tbl_detallecompra
                WHERE id_compra = NEW.id_compra
            LOOP
                SELECT stock INTO value_stock_actual
                FROM public.sgc_tbl_producto
                WHERE id_producto = rec.id_producto
                FOR UPDATE;

                IF value_stock_actual < rec.cantidad THEN
                    RAISE EXCEPTION 'No se puede cambiar el estado de la compra % a %: stock disponible (%) insuficiente para revertir % unidades del producto %.',
                        NEW.id_compra, NEW.estado, value_stock_actual, rec.cantidad, rec.id_producto;
                END IF;

                UPDATE public.sgc_tbl_producto
                SET stock = stock - rec.cantidad
                WHERE id_producto = rec.id_producto;
            END LOOP;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_detallecompra_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_estado_old VARCHAR(15);
    value_estado_new VARCHAR(15);
    value_stock_actual INTEGER;
    value_delta INTEGER;
BEGIN
    IF TG_OP = 'INSERT' THEN
        SELECT estado INTO value_estado_new
        FROM public.sgc_tbl_compra
        WHERE id_compra = NEW.id_compra;

        IF value_estado_new = 'COMPLETADA' THEN
            UPDATE public.sgc_tbl_producto
            SET stock = stock + NEW.cantidad
            WHERE id_producto = NEW.id_producto;
        END IF;

        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        SELECT estado INTO value_estado_old
        FROM public.sgc_tbl_compra
        WHERE id_compra = OLD.id_compra;

        IF value_estado_old = 'COMPLETADA' THEN
            SELECT stock INTO value_stock_actual
            FROM public.sgc_tbl_producto
            WHERE id_producto = OLD.id_producto
            FOR UPDATE;

            IF value_stock_actual < OLD.cantidad THEN
                RAISE EXCEPTION 'No se puede eliminar el detalle de compra: el stock disponible (%) es insuficiente para revertir % unidades del producto %.',
                    value_stock_actual, OLD.cantidad, OLD.id_producto;
            END IF;

            UPDATE public.sgc_tbl_producto
            SET stock = stock - OLD.cantidad
            WHERE id_producto = OLD.id_producto;
        END IF;

        RETURN OLD;

    ELSIF TG_OP = 'UPDATE' THEN
        SELECT estado INTO value_estado_old
        FROM public.sgc_tbl_compra
        WHERE id_compra = OLD.id_compra;

        SELECT estado INTO value_estado_new
        FROM public.sgc_tbl_compra
        WHERE id_compra = NEW.id_compra;

        IF value_estado_old = 'COMPLETADA'
           AND value_estado_new = 'COMPLETADA'
           AND OLD.id_producto = NEW.id_producto THEN
            value_delta := NEW.cantidad - OLD.cantidad;

            IF value_delta <> 0 THEN
                SELECT stock INTO value_stock_actual
                FROM public.sgc_tbl_producto
                WHERE id_producto = NEW.id_producto
                FOR UPDATE;

                IF value_stock_actual + value_delta < 0 THEN
                    RAISE EXCEPTION 'No se puede modificar el detalle de compra: el stock disponible (%) quedaría negativo al ajustar % unidades del producto %.',
                        value_stock_actual, value_delta, NEW.id_producto;
                END IF;

                UPDATE public.sgc_tbl_producto
                SET stock = stock + value_delta
                WHERE id_producto = NEW.id_producto;
            END IF;
        ELSE
            IF value_estado_old = 'COMPLETADA' THEN
                SELECT stock INTO value_stock_actual
                FROM public.sgc_tbl_producto
                WHERE id_producto = OLD.id_producto
                FOR UPDATE;

                IF value_stock_actual < OLD.cantidad THEN
                    RAISE EXCEPTION 'No se puede modificar el detalle de compra: el stock disponible (%) es insuficiente para revertir % unidades del producto %.',
                        value_stock_actual, OLD.cantidad, OLD.id_producto;
                END IF;

                UPDATE public.sgc_tbl_producto
                SET stock = stock - OLD.cantidad
                WHERE id_producto = OLD.id_producto;
            END IF;

            IF value_estado_new = 'COMPLETADA' THEN
                UPDATE public.sgc_tbl_producto
                SET stock = stock + NEW.cantidad
                WHERE id_producto = NEW.id_producto;
            END IF;
        END IF;

        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_detallecompra_total() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE public.sgc_tbl_compra
        SET total = public.fn_sgc_calcular_total_compra(NEW.id_compra)
        WHERE id_compra = NEW.id_compra;
        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        UPDATE public.sgc_tbl_compra
        SET total = public.fn_sgc_calcular_total_compra(OLD.id_compra)
        WHERE id_compra = OLD.id_compra;
        RETURN OLD;

    ELSIF TG_OP = 'UPDATE' THEN
        UPDATE public.sgc_tbl_compra
        SET total = public.fn_sgc_calcular_total_compra(NEW.id_compra)
        WHERE id_compra = NEW.id_compra;

        IF OLD.id_compra <> NEW.id_compra THEN
            UPDATE public.sgc_tbl_compra
            SET total = public.fn_sgc_calcular_total_compra(OLD.id_compra)
            WHERE id_compra = OLD.id_compra;
        END IF;

        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_detalleventa_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_estado_old VARCHAR(15);
    value_estado_new VARCHAR(15);
    value_stock_actual INTEGER;
    value_nombre_prod VARCHAR(150);
    value_delta INTEGER;
BEGIN
    IF TG_OP = 'INSERT' THEN
        SELECT estado INTO value_estado_new
        FROM public.sgc_tbl_venta
        WHERE id_venta = NEW.id_venta;

        IF value_estado_new = 'COMPLETADA' THEN
            SELECT nombre, stock INTO value_nombre_prod, value_stock_actual
            FROM public.sgc_tbl_producto
            WHERE id_producto = NEW.id_producto
            FOR UPDATE;

            IF value_stock_actual < NEW.cantidad THEN
                RAISE EXCEPTION 'Stock insuficiente para el producto % (disponible: %, solicitado: %).',
                    value_nombre_prod, value_stock_actual, NEW.cantidad;
            END IF;

            UPDATE public.sgc_tbl_producto
            SET stock = stock - NEW.cantidad
            WHERE id_producto = NEW.id_producto;
        END IF;

        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        SELECT estado INTO value_estado_old
        FROM public.sgc_tbl_venta
        WHERE id_venta = OLD.id_venta;

        IF value_estado_old = 'COMPLETADA' THEN
            UPDATE public.sgc_tbl_producto
            SET stock = stock + OLD.cantidad
            WHERE id_producto = OLD.id_producto;
        END IF;

        RETURN OLD;

    ELSIF TG_OP = 'UPDATE' THEN
        SELECT estado INTO value_estado_old
        FROM public.sgc_tbl_venta
        WHERE id_venta = OLD.id_venta;

        SELECT estado INTO value_estado_new
        FROM public.sgc_tbl_venta
        WHERE id_venta = NEW.id_venta;

        IF value_estado_old = 'COMPLETADA'
           AND value_estado_new = 'COMPLETADA'
           AND OLD.id_producto = NEW.id_producto THEN
            value_delta := NEW.cantidad - OLD.cantidad;

            IF value_delta <> 0 THEN
                SELECT nombre, stock INTO value_nombre_prod, value_stock_actual
                FROM public.sgc_tbl_producto
                WHERE id_producto = NEW.id_producto
                FOR UPDATE;

                IF value_delta > 0 AND value_stock_actual < value_delta THEN
                    RAISE EXCEPTION 'Stock insuficiente para incrementar la venta del producto % (disponible: %, adicional requerido: %).',
                        value_nombre_prod, value_stock_actual, value_delta;
                END IF;

                UPDATE public.sgc_tbl_producto
                SET stock = stock - value_delta
                WHERE id_producto = NEW.id_producto;
            END IF;
        ELSE
            IF value_estado_old = 'COMPLETADA' THEN
                UPDATE public.sgc_tbl_producto
                SET stock = stock + OLD.cantidad
                WHERE id_producto = OLD.id_producto;
            END IF;

            IF value_estado_new = 'COMPLETADA' THEN
                SELECT nombre, stock INTO value_nombre_prod, value_stock_actual
                FROM public.sgc_tbl_producto
                WHERE id_producto = NEW.id_producto
                FOR UPDATE;

                IF value_stock_actual < NEW.cantidad THEN
                    RAISE EXCEPTION 'Stock insuficiente para el producto % (disponible: %, solicitado: %).',
                        value_nombre_prod, value_stock_actual, NEW.cantidad;
                END IF;

                UPDATE public.sgc_tbl_producto
                SET stock = stock - NEW.cantidad
                WHERE id_producto = NEW.id_producto;
            END IF;
        END IF;

        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_detalleventa_total() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE public.sgc_tbl_venta
        SET total = public.fn_sgc_calcular_total_venta(NEW.id_venta)
        WHERE id_venta = NEW.id_venta;
        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        UPDATE public.sgc_tbl_venta
        SET total = public.fn_sgc_calcular_total_venta(OLD.id_venta)
        WHERE id_venta = OLD.id_venta;
        RETURN OLD;

    ELSIF TG_OP = 'UPDATE' THEN
        UPDATE public.sgc_tbl_venta
        SET total = public.fn_sgc_calcular_total_venta(NEW.id_venta)
        WHERE id_venta = NEW.id_venta;

        IF OLD.id_venta <> NEW.id_venta THEN
            UPDATE public.sgc_tbl_venta
            SET total = public.fn_sgc_calcular_total_venta(OLD.id_venta)
            WHERE id_venta = OLD.id_venta;
        END IF;

        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_pago_validar_saldo() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_estado_venta VARCHAR(15);
    value_total_venta NUMERIC(10,2);
    value_total_pagado NUMERIC(10,2);
    value_saldo_disponible NUMERIC(10,2);
BEGIN
    IF NEW.estado = 'CONFIRMADO' THEN
        SELECT estado INTO value_estado_venta
        FROM public.sgc_tbl_venta
        WHERE id_venta = NEW.id_venta
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'La venta con id % no existe.', NEW.id_venta;
        END IF;

        IF value_estado_venta = 'ANULADA' THEN
            RAISE EXCEPTION 'No se puede confirmar un pago para la venta % porque está ANULADA.', NEW.id_venta;
        END IF;

        value_total_venta := public.fn_sgc_calcular_total_venta(NEW.id_venta);

        SELECT COALESCE(SUM(monto), 0.00)
        INTO value_total_pagado
        FROM public.sgc_tbl_pago
        WHERE id_venta = NEW.id_venta
          AND estado = 'CONFIRMADO'
          AND (TG_OP = 'INSERT' OR id_pago <> OLD.id_pago);

        value_saldo_disponible := GREATEST(value_total_venta - value_total_pagado, 0.00);

        IF NEW.monto > value_saldo_disponible THEN
            RAISE EXCEPTION 'El pago confirmado (%) supera el saldo pendiente (%) de la venta %.',
                NEW.monto, value_saldo_disponible, NEW.id_venta;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_venta_auditoria() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.sgc_tbl_auditoria_venta (
            id_venta, operacion, usuario_bd, datos_anteriores, datos_nuevos
        )
        VALUES (
            NEW.id_venta, 'INSERT', CURRENT_USER, NULL, TO_JSONB(NEW)
        );
        RETURN NEW;

    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO public.sgc_tbl_auditoria_venta (
            id_venta, operacion, usuario_bd, datos_anteriores, datos_nuevos
        )
        VALUES (
            NEW.id_venta, 'UPDATE', CURRENT_USER, TO_JSONB(OLD), TO_JSONB(NEW)
        );
        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO public.sgc_tbl_auditoria_venta (
            id_venta, operacion, usuario_bd, datos_anteriores, datos_nuevos
        )
        VALUES (
            OLD.id_venta, 'DELETE', CURRENT_USER, TO_JSONB(OLD), NULL
        );
        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$;

CREATE FUNCTION public.fn_trg_sgc_venta_cambio_estado_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    rec RECORD;
    value_stock_actual INTEGER;
    value_nombre_prod VARCHAR(150);
BEGIN
    IF OLD.estado IS DISTINCT FROM NEW.estado THEN
        IF OLD.estado = 'COMPLETADA' AND NEW.estado <> 'COMPLETADA' THEN
            FOR rec IN
                SELECT id_producto, cantidad
                FROM public.sgc_tbl_detalleventa
                WHERE id_venta = NEW.id_venta
            LOOP
                UPDATE public.sgc_tbl_producto
                SET stock = stock + rec.cantidad
                WHERE id_producto = rec.id_producto;
            END LOOP;

        ELSIF OLD.estado <> 'COMPLETADA' AND NEW.estado = 'COMPLETADA' THEN
            FOR rec IN
                SELECT id_producto, cantidad
                FROM public.sgc_tbl_detalleventa
                WHERE id_venta = NEW.id_venta
            LOOP
                SELECT nombre, stock INTO value_nombre_prod, value_stock_actual
                FROM public.sgc_tbl_producto
                WHERE id_producto = rec.id_producto
                FOR UPDATE;

                IF value_stock_actual < rec.cantidad THEN
                    RAISE EXCEPTION 'Stock insuficiente para completar la venta %: producto % (disponible: %, solicitado: %).',
                        NEW.id_venta, value_nombre_prod, value_stock_actual, rec.cantidad;
                END IF;

                UPDATE public.sgc_tbl_producto
                SET stock = stock - rec.cantidad
                WHERE id_producto = rec.id_producto;
            END LOOP;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- --- PROCEDIMIENTOS ALMACENADOS ---

CREATE PROCEDURE public.proc_sgc_registrar_compra(IN input_id_proveedor uuid, IN input_id_empleado uuid, IN input_numero_factura character varying, IN input_detalle_compra jsonb)
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_id_compra UUID;
    value_detalle_compra JSONB;
    value_id_producto UUID;
    value_cantidad_prod INTEGER;
    value_costo_unit NUMERIC(10,2);
    value_total NUMERIC(10,2);
    value_error TEXT;
    value_codigo_error TEXT;
BEGIN
    BEGIN
        IF NOT EXISTS(
            SELECT 1 FROM sgc_tbl_proveedor WHERE id_proveedor = input_id_proveedor AND estado = TRUE
        ) THEN
            RAISE EXCEPTION 'El proveedor no existe o está en estado inactivo.';
        END IF;

        IF NOT EXISTS(
            SELECT 1 FROM sgc_tbl_empleado WHERE id_empleado = input_id_empleado AND estado = TRUE
        ) THEN
            RAISE EXCEPTION 'El empleado no existe o está en estado inactivo.';
        END IF;

        IF input_numero_factura IS NULL OR TRIM(input_numero_factura) = '' THEN
            RAISE EXCEPTION 'El número de factura es obligatorio.';
        END IF;

        IF EXISTS(
            SELECT 1 FROM sgc_tbl_compra WHERE id_proveedor = input_id_proveedor AND numero_factura = input_numero_factura
        ) THEN
            RAISE EXCEPTION 'El número de factura ya se encuentra registrado.';
        END IF;

        IF input_detalle_compra IS NULL OR JSONB_TYPEOF(input_detalle_compra) <> 'array' THEN
            RAISE EXCEPTION 'El detalle de compra debe ser un array JSON.';
        END IF;

        IF JSONB_ARRAY_LENGTH(input_detalle_compra) = 0 THEN
            RAISE EXCEPTION 'El detalle de compra está vacío.';
        END IF;

        INSERT INTO public.sgc_tbl_compra(id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado)
        VALUES (uuid_generate_v4(), CURRENT_DATE, 0, input_id_proveedor, input_id_empleado, input_numero_factura, 'COMPLETADA')
        RETURNING id_compra INTO value_id_compra;

        FOR value_detalle_compra IN
            SELECT value FROM JSONB_ARRAY_ELEMENTS(input_detalle_compra)
        LOOP
            IF JSONB_TYPEOF(value_detalle_compra) <> 'object' THEN 
                RAISE EXCEPTION 'Cada detalle de producto debe ser un objeto JSON';
            END IF;

            value_id_producto := (value_detalle_compra ->> 'id_producto')::UUID;
            value_cantidad_prod := (value_detalle_compra ->> 'cantidad')::INTEGER;
            value_costo_unit := (value_detalle_compra ->> 'costo_unitario')::NUMERIC(10,2);

            IF NOT EXISTS(
                SELECT 1 FROM sgc_tbl_producto WHERE id_producto = value_id_producto AND estado = TRUE
            ) THEN
                RAISE EXCEPTION 'El producto % no existe o está en estado inactivo.', value_id_producto; 
            END IF;

            IF value_cantidad_prod IS NULL OR value_cantidad_prod <= 0 THEN
                RAISE EXCEPTION 'Cantidad no válida para el producto %', value_id_producto;
            END IF;

            IF value_costo_unit IS NULL OR value_costo_unit <= 0 OR value_costo_unit = 'NaN'::NUMERIC THEN
                RAISE EXCEPTION 'Costo no válido para el producto %', value_id_producto;
            END IF;

            IF EXISTS(
                SELECT 1 FROM sgc_tbl_detallecompra WHERE id_compra = value_id_compra AND id_producto = value_id_producto
            ) THEN
                RAISE EXCEPTION 'El producto % está repetido en la compra.', value_id_producto; 
            END IF;

            INSERT INTO public.sgc_tbl_detallecompra(id_det_compra, id_compra, id_producto, cantidad, costo_unitario)
            VALUES (uuid_generate_v4(), value_id_compra, value_id_producto, value_cantidad_prod, value_costo_unit);
        END LOOP;

        SELECT COALESCE(SUM(subtotal), 0)
        INTO value_total
        FROM sgc_tbl_detallecompra
        WHERE id_compra = value_id_compra;

        UPDATE public.sgc_tbl_compra
            SET total = value_total
        WHERE id_compra = value_id_compra;

    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS           
                value_error = MESSAGE_TEXT,
                value_codigo_error = RETURNED_SQLSTATE;
    END;

    IF value_error IS NOT NULL THEN
        ROLLBACK;
        RAISE EXCEPTION USING 
            MESSAGE = 'La compra no se registró: ' || value_error,
            ERRCODE = value_codigo_error;
    ELSE
        COMMIT;
        RAISE NOTICE 'La compra fue realizada con éxito. El id compra es %', value_id_compra;
    END IF;
END;
$$;

CREATE PROCEDURE public.proc_sgc_registrar_pago(IN input_id_venta uuid, IN input_monto numeric, IN input_metodo_pago character varying, IN input_referencia character varying, IN input_estado character varying DEFAULT 'CONFIRMADO'::character varying)
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_id_pago UUID;
    value_estado_venta VARCHAR(15);
    value_estado_pago VARCHAR(20);
    value_metodo_pago VARCHAR(20);
    value_referencia VARCHAR(300);
    value_saldo_pendiente NUMERIC(10,2);
    value_error TEXT;
    value_codigo_error TEXT;
BEGIN
    BEGIN
        value_estado_pago := UPPER(TRIM(COALESCE(input_estado, '')));
        value_metodo_pago := UPPER(TRIM(COALESCE(input_metodo_pago, '')));
        value_referencia := TRIM(COALESCE(input_referencia, ''));

        SELECT estado
        INTO value_estado_venta
        FROM public.sgc_tbl_venta
        WHERE id_venta = input_id_venta
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'La venta con id % no existe.', input_id_venta;
        END IF;

        IF value_estado_venta = 'ANULADA' THEN
            RAISE EXCEPTION 'No se pueden registrar pagos para una venta ANULADA.';
        END IF;

        IF input_monto IS NULL OR input_monto <= 0 OR input_monto = 'NaN'::NUMERIC THEN
            RAISE EXCEPTION 'El monto del pago debe ser mayor a cero.';
        END IF;

        IF value_metodo_pago = '' THEN
            RAISE EXCEPTION 'El método de pago es obligatorio.';
        END IF;

        IF value_referencia = '' THEN
            RAISE EXCEPTION 'La referencia del pago es obligatoria.';
        END IF;

        IF value_estado_pago NOT IN ('PENDIENTE', 'CONFIRMADO') THEN
            RAISE EXCEPTION 'Estado de pago no válido (%). Solo se permite PENDIENTE o CONFIRMADO.', value_estado_pago;
        END IF;

        value_saldo_pendiente := public.fn_sgc_calcular_saldo_pendiente(input_id_venta);

        IF value_estado_pago = 'CONFIRMADO' THEN
            IF value_saldo_pendiente <= 0 THEN
                RAISE EXCEPTION 'La venta % no tiene saldo pendiente de pago.', input_id_venta;
            END IF;

            IF input_monto > value_saldo_pendiente THEN
                RAISE EXCEPTION 'El monto del pago (%) supera el saldo pendiente (%) de la venta %.',
                    input_monto, value_saldo_pendiente, input_id_venta;
            END IF;
        END IF;

        INSERT INTO public.sgc_tbl_pago (
            id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado
        )
        VALUES (
            uuid_generate_v4(), input_id_venta, CURRENT_DATE, input_monto, value_metodo_pago, value_referencia, value_estado_pago
        )
        RETURNING id_pago INTO value_id_pago;

        value_saldo_pendiente := public.fn_sgc_calcular_saldo_pendiente(input_id_venta);

    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS
                value_error = MESSAGE_TEXT,
                value_codigo_error = RETURNED_SQLSTATE;
    END;

    IF value_error IS NOT NULL THEN
        ROLLBACK;
        RAISE EXCEPTION USING
            MESSAGE = 'El pago no se registró: ' || value_error,
            ERRCODE = value_codigo_error;
    ELSE
        COMMIT;
        RAISE NOTICE 'El pago fue registrado con éxito. id_pago: %. Saldo pendiente actual: %',
            value_id_pago, value_saldo_pendiente;
    END IF;
END;
$$;

COMMENT ON PROCEDURE public.proc_sgc_registrar_pago(IN input_id_venta uuid, IN input_monto numeric, IN input_metodo_pago character varying, IN input_referencia character varying, IN input_estado character varying) IS 'Registra un pago asociado a una venta validando existencia, estado de la venta, monto y saldo pendiente.';

CREATE PROCEDURE public.proc_sgc_registrar_venta(IN input_id_cliente uuid, IN input_id_empleado uuid, IN input_numero_factura character varying, IN input_detalle_venta jsonb, IN input_estado character varying DEFAULT 'COMPLETADA'::character varying)
    LANGUAGE plpgsql
    AS $$
DECLARE
    value_id_venta UUID;
    value_estado VARCHAR(15);
    value_numero_factura VARCHAR(30);
    value_detalle_venta JSONB;
    value_id_producto UUID;
    value_cantidad_prod INTEGER;
    value_precio_unit NUMERIC(10,2);
    value_stock_actual INTEGER;
    value_nombre_prod VARCHAR(150);
    value_error TEXT;
    value_codigo_error TEXT;
BEGIN
    BEGIN
        value_estado := UPPER(TRIM(COALESCE(input_estado, '')));
        value_numero_factura := TRIM(COALESCE(input_numero_factura, ''));

        IF NOT EXISTS (
            SELECT 1 FROM public.sgc_tbl_cliente
            WHERE id_cliente = input_id_cliente AND estado = TRUE
        ) THEN
            RAISE EXCEPTION 'El cliente no existe o está en estado inactivo.';
        END IF;

        IF NOT EXISTS (
            SELECT 1 FROM public.sgc_tbl_empleado
            WHERE id_empleado = input_id_empleado AND estado = TRUE
        ) THEN
            RAISE EXCEPTION 'El empleado no existe o está en estado inactivo.';
        END IF;

        IF value_numero_factura = '' THEN
            RAISE EXCEPTION 'El número de factura es obligatorio.';
        END IF;

        IF EXISTS (
            SELECT 1 FROM public.sgc_tbl_venta
            WHERE TRIM(numero_factura) = value_numero_factura
        ) THEN
            RAISE EXCEPTION 'El número de factura % ya se encuentra registrado.', value_numero_factura;
        END IF;

        IF value_estado NOT IN ('PENDIENTE', 'COMPLETADA') THEN
            RAISE EXCEPTION 'Estado de venta no válido (%). Solo se permite PENDIENTE o COMPLETADA.', value_estado;
        END IF;

        IF input_detalle_venta IS NULL OR JSONB_TYPEOF(input_detalle_venta) <> 'array' THEN
            RAISE EXCEPTION 'El detalle de venta debe ser un array JSON.';
        END IF;

        IF JSONB_ARRAY_LENGTH(input_detalle_venta) = 0 THEN
            RAISE EXCEPTION 'El detalle de venta está vacío.';
        END IF;

        INSERT INTO public.sgc_tbl_venta (
            id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado
        )
        VALUES (
            uuid_generate_v4(), CURRENT_DATE, 0.00, input_id_cliente, input_id_empleado, value_numero_factura, value_estado
        )
        RETURNING id_venta INTO value_id_venta;

        FOR value_detalle_venta IN
            SELECT value FROM JSONB_ARRAY_ELEMENTS(input_detalle_venta)
        LOOP
            IF JSONB_TYPEOF(value_detalle_venta) <> 'object' THEN
                RAISE EXCEPTION 'Cada detalle de producto debe ser un objeto JSON.';
            END IF;

            value_id_producto := (value_detalle_venta ->> 'id_producto')::UUID;
            value_cantidad_prod := (value_detalle_venta ->> 'cantidad')::INTEGER;

            IF value_id_producto IS NULL THEN
                RAISE EXCEPTION 'El campo id_producto es obligatorio en cada detalle.';
            END IF;

            SELECT nombre, stock, precio
            INTO value_nombre_prod, value_stock_actual, value_precio_unit
            FROM public.sgc_tbl_producto
            WHERE id_producto = value_id_producto AND estado = TRUE
            FOR UPDATE;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'El producto % no existe o está en estado inactivo.', value_id_producto;
            END IF;

            IF value_detalle_venta ? 'precio_unitario' THEN
                value_precio_unit := (value_detalle_venta ->> 'precio_unitario')::NUMERIC(10,2);
            END IF;

            IF value_cantidad_prod IS NULL OR value_cantidad_prod <= 0 THEN
                RAISE EXCEPTION 'Cantidad no válida para el producto %.', value_nombre_prod;
            END IF;

            IF value_precio_unit IS NULL OR value_precio_unit <= 0 OR value_precio_unit = 'NaN'::NUMERIC THEN
                RAISE EXCEPTION 'Precio unitario no válido para el producto %.', value_nombre_prod;
            END IF;

            IF EXISTS (
                SELECT 1 FROM public.sgc_tbl_detalleventa
                WHERE id_venta = value_id_venta AND id_producto = value_id_producto
            ) THEN
                RAISE EXCEPTION 'El producto % está repetido en la venta.', value_nombre_prod;
            END IF;

            IF value_estado = 'COMPLETADA' AND value_stock_actual < value_cantidad_prod THEN
                RAISE EXCEPTION 'Stock insuficiente para el producto % (disponible: %, solicitado: %).',
                    value_nombre_prod, value_stock_actual, value_cantidad_prod;
            END IF;

            INSERT INTO public.sgc_tbl_detalleventa (
                id_det_venta, id_venta, id_producto, cantidad, precio_unitario
            )
            VALUES (
                uuid_generate_v4(), value_id_venta, value_id_producto, value_cantidad_prod, value_precio_unit
            );
        END LOOP;

    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS
                value_error = MESSAGE_TEXT,
                value_codigo_error = RETURNED_SQLSTATE;
    END;

    IF value_error IS NOT NULL THEN
        ROLLBACK;
        RAISE EXCEPTION USING
            MESSAGE = 'La venta no se registró: ' || value_error,
            ERRCODE = value_codigo_error;
    ELSE
        COMMIT;
        RAISE NOTICE 'La venta fue registrada con éxito. El id_venta es %', value_id_venta;
    END IF;
END;
$$;

COMMENT ON PROCEDURE public.proc_sgc_registrar_venta(IN input_id_cliente uuid, IN input_id_empleado uuid, IN input_numero_factura character varying, IN input_detalle_venta jsonb, IN input_estado character varying) IS 'Registra una venta con su detalle en formato JSONB, validando cliente, empleado, factura, productos, precios y stock.';

-- --- DISPARADORES (TRIGGERS) ---

CREATE TRIGGER trg_sgc_compra_cambio_estado_stock AFTER UPDATE OF estado ON public.sgc_tbl_compra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_compra_cambio_estado_stock();

CREATE TRIGGER trg_sgc_detallecompra_stock BEFORE INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detallecompra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detallecompra_stock();

CREATE TRIGGER trg_sgc_detallecompra_total AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detallecompra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detallecompra_total();

CREATE TRIGGER trg_sgc_detalleventa_stock BEFORE INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detalleventa FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detalleventa_stock();

CREATE TRIGGER trg_sgc_detalleventa_total AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detalleventa FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detalleventa_total();

CREATE TRIGGER trg_sgc_pago_validar_saldo BEFORE INSERT OR UPDATE ON public.sgc_tbl_pago FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_pago_validar_saldo();

CREATE TRIGGER trg_sgc_venta_auditoria AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_venta FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_venta_auditoria();

CREATE TRIGGER trg_sgc_venta_cambio_estado_stock AFTER UPDATE OF estado ON public.sgc_tbl_venta FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_venta_cambio_estado_stock();
