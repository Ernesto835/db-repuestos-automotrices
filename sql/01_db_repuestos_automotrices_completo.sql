--
-- PostgreSQL database dump
--

\restrict NHyxENFbhcKJymRscZXpwd5SW0rQplnBP4209mW6ES6zcvCZscABlx9BeDEo64Q

-- Dumped from database version 17.10
-- Dumped by pg_dump version 17.10

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: uuid-ossp; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA public;


--
-- Name: EXTENSION "uuid-ossp"; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION "uuid-ossp" IS 'generate universally unique identifiers (UUIDs)';


--
-- Name: fn_sgc_calcular_saldo_pendiente(uuid); Type: FUNCTION; Schema: public; Owner: -
--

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

    -- Una venta anulada no mantiene saldo pendiente exigible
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


--
-- Name: FUNCTION fn_sgc_calcular_saldo_pendiente(input_id_venta uuid); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON FUNCTION public.fn_sgc_calcular_saldo_pendiente(input_id_venta uuid) IS 'Calcula el saldo pendiente de pago de una venta restando los pagos en estado CONFIRMADO al total de la venta.';


--
-- Name: fn_sgc_calcular_total_compra(uuid); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: FUNCTION fn_sgc_calcular_total_compra(input_id_compra uuid); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON FUNCTION public.fn_sgc_calcular_total_compra(input_id_compra uuid) IS 'Calcula el valor total de una compra sumando el subtotal de todos sus detalles.';


--
-- Name: fn_sgc_calcular_total_venta(uuid); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: FUNCTION fn_sgc_calcular_total_venta(input_id_venta uuid); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON FUNCTION public.fn_sgc_calcular_total_venta(input_id_venta uuid) IS 'Calcula el valor total de una venta sumando el subtotal de todos sus detalles.';


--
-- Name: fn_sgc_consultar_stock_producto(uuid); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: FUNCTION fn_sgc_consultar_stock_producto(input_id_producto uuid); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON FUNCTION public.fn_sgc_consultar_stock_producto(input_id_producto uuid) IS 'Retorna la cantidad de unidades disponibles en inventario para un producto dado.';


--
-- Name: fn_trg_sgc_compra_cambio_estado_stock(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_trg_sgc_compra_cambio_estado_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    rec RECORD;
    value_stock_actual INTEGER;
BEGIN
    IF OLD.estado IS DISTINCT FROM NEW.estado THEN
        -- Si la compra pasa a COMPLETADA, incrementar stock de todos sus detalles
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

        -- Si la compra deja de estar COMPLETADA (ej. pasa a ANULADA o PENDIENTE), revertir stock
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


--
-- Name: fn_trg_sgc_detallecompra_stock(); Type: FUNCTION; Schema: public; Owner: -
--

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

        -- Caso optimizado: mismo producto y ambas compras completadas (se aplica solo la diferencia neta)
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
            -- Revertir efecto de la fila anterior si correspondía a una compra completada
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

            -- Aplicar efecto de la fila nueva si corresponde a una compra completada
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


--
-- Name: fn_trg_sgc_detallecompra_total(); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: fn_trg_sgc_detalleventa_stock(); Type: FUNCTION; Schema: public; Owner: -
--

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

        -- Caso optimizado: mismo producto y ambas ventas completadas (se aplica solo la diferencia neta)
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
            -- Reponer stock de la fila anterior si correspondía a una venta completada
            IF value_estado_old = 'COMPLETADA' THEN
                UPDATE public.sgc_tbl_producto
                SET stock = stock + OLD.cantidad
                WHERE id_producto = OLD.id_producto;
            END IF;

            -- Descontar stock de la fila nueva si corresponde a una venta completada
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


--
-- Name: fn_trg_sgc_detalleventa_total(); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: fn_trg_sgc_pago_validar_saldo(); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: fn_trg_sgc_venta_auditoria(); Type: FUNCTION; Schema: public; Owner: -
--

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


--
-- Name: fn_trg_sgc_venta_cambio_estado_stock(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_trg_sgc_venta_cambio_estado_stock() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    rec RECORD;
    value_stock_actual INTEGER;
    value_nombre_prod VARCHAR(150);
BEGIN
    IF OLD.estado IS DISTINCT FROM NEW.estado THEN
        -- Si la venta deja de estar COMPLETADA (ej. pasa a ANULADA o PENDIENTE), reponer stock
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

        -- Si la venta pasa a COMPLETADA, validar y descontar stock de todos sus detalles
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


--
-- Name: proc_sgc_registrar_compra(uuid, uuid, character varying, jsonb); Type: PROCEDURE; Schema: public; Owner: -
--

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
        -- VALIDACIONES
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

        -- REGISTRAR CABECERA DE COMPRA
        INSERT INTO public.sgc_tbl_compra(id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado)
        VALUES (uuid_generate_v4(), CURRENT_DATE, 0, input_id_proveedor, input_id_empleado, input_numero_factura, 'COMPLETADA')
        RETURNING id_compra INTO value_id_compra;

        -- RECORRER DETALLE DE COMPRA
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


--
-- Name: proc_sgc_registrar_pago(uuid, numeric, character varying, character varying, character varying); Type: PROCEDURE; Schema: public; Owner: -
--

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

        -- VALIDACIONES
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


--
-- Name: PROCEDURE proc_sgc_registrar_pago(IN input_id_venta uuid, IN input_monto numeric, IN input_metodo_pago character varying, IN input_referencia character varying, IN input_estado character varying); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON PROCEDURE public.proc_sgc_registrar_pago(IN input_id_venta uuid, IN input_monto numeric, IN input_metodo_pago character varying, IN input_referencia character varying, IN input_estado character varying) IS 'Registra un pago asociado a una venta validando existencia, estado de la venta, monto y saldo pendiente.';


--
-- Name: proc_sgc_registrar_venta(uuid, uuid, character varying, jsonb, character varying); Type: PROCEDURE; Schema: public; Owner: -
--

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

        -- VALIDACIONES DE CABECERA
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

        -- REGISTRAR CABECERA DE VENTA (el total se actualiza automáticamente por trigger)
        INSERT INTO public.sgc_tbl_venta (
            id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado
        )
        VALUES (
            uuid_generate_v4(), CURRENT_DATE, 0.00, input_id_cliente, input_id_empleado, value_numero_factura, value_estado
        )
        RETURNING id_venta INTO value_id_venta;

        -- RECORRER DETALLE DE VENTA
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

            -- Si se envía precio_unitario en el JSON, se valida y se utiliza; si se omite, se toma el precio del catálogo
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

            -- El stock y el total de la venta se actualizan automáticamente mediante triggers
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


--
-- Name: PROCEDURE proc_sgc_registrar_venta(IN input_id_cliente uuid, IN input_id_empleado uuid, IN input_numero_factura character varying, IN input_detalle_venta jsonb, IN input_estado character varying); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON PROCEDURE public.proc_sgc_registrar_venta(IN input_id_cliente uuid, IN input_id_empleado uuid, IN input_numero_factura character varying, IN input_detalle_venta jsonb, IN input_estado character varying) IS 'Registra una venta con su detalle en formato JSONB, validando cliente, empleado, factura, productos, precios y stock.';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: sgc_tbl_auditoria_venta; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_auditoria_venta (
    id_auditoria uuid DEFAULT gen_random_uuid() NOT NULL,
    id_venta uuid NOT NULL,
    operacion character varying(10) NOT NULL,
    fecha_hora timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    usuario_bd character varying(100) DEFAULT CURRENT_USER NOT NULL,
    datos_anteriores jsonb,
    datos_nuevos jsonb,
    CONSTRAINT sgc_tbl_auditoria_venta_operacion_check CHECK (((operacion)::text = ANY ((ARRAY['INSERT'::character varying, 'UPDATE'::character varying, 'DELETE'::character varying])::text[])))
);


--
-- Name: TABLE sgc_tbl_auditoria_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_auditoria_venta IS 'Historial de auditoría de inserciones, modificaciones y eliminaciones sobre sgc_tbl_venta.';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.id_auditoria; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.id_auditoria IS 'Identificador único del registro de auditoría.';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.id_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.id_venta IS 'Identificador de la venta afectada (sin FK para conservar el historial ante eliminaciones).';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.operacion; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.operacion IS 'Tipo de operación DML ejecutada (INSERT, UPDATE o DELETE).';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.fecha_hora; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.fecha_hora IS 'Fecha y hora exacta en que se ejecutó la operación.';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.usuario_bd; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.usuario_bd IS 'Usuario de PostgreSQL que ejecutó la operación.';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.datos_anteriores; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.datos_anteriores IS 'Estado de la fila antes de la modificación o eliminación (formato JSONB).';


--
-- Name: COLUMN sgc_tbl_auditoria_venta.datos_nuevos; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.datos_nuevos IS 'Estado de la fila después de la inserción o modificación (formato JSONB).';


--
-- Name: sgc_tbl_categoria; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_categoria (
    id_categoria uuid DEFAULT gen_random_uuid() NOT NULL,
    nombre character varying(150) NOT NULL,
    descripcion text,
    estado boolean DEFAULT true NOT NULL
);


--
-- Name: TABLE sgc_tbl_categoria; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_categoria IS 'Almacena las categorías para clasificar los productos.';


--
-- Name: COLUMN sgc_tbl_categoria.id_categoria; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_categoria.id_categoria IS 'Identificador único (UUID) de la categoría.';


--
-- Name: COLUMN sgc_tbl_categoria.nombre; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_categoria.nombre IS 'Nombre de la categoría de productos.';


--
-- Name: COLUMN sgc_tbl_categoria.descripcion; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_categoria.descripcion IS 'Descripción detallada de lo que abarca la categoría.';


--
-- Name: COLUMN sgc_tbl_categoria.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_categoria.estado IS 'Estado lógico del registro (true = activo, false = inactivo).';


--
-- Name: sgc_tbl_cliente; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_cliente (
    id_cliente uuid DEFAULT gen_random_uuid() NOT NULL,
    cedula character(10) NOT NULL,
    nombre character varying(150) NOT NULL,
    correo character varying(150) NOT NULL,
    telefono character(10),
    direccion character varying(200),
    estado boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_sgc_tbl_cliente_cedula CHECK ((cedula ~ '^[0-9]{10}$'::text))
);


--
-- Name: TABLE sgc_tbl_cliente; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_cliente IS 'Registra la información personal y de contacto de los clientes.';


--
-- Name: COLUMN sgc_tbl_cliente.id_cliente; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.id_cliente IS 'Identificador único (UUID) del cliente.';


--
-- Name: COLUMN sgc_tbl_cliente.cedula; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.cedula IS 'Número de cédula de identidad del cliente (10 dígitos).';


--
-- Name: COLUMN sgc_tbl_cliente.nombre; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.nombre IS 'Nombre completo del cliente.';


--
-- Name: COLUMN sgc_tbl_cliente.correo; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.correo IS 'Dirección de correo electrónico de contacto.';


--
-- Name: COLUMN sgc_tbl_cliente.telefono; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.telefono IS 'Número de teléfono o celular del cliente (10 dígitos).';


--
-- Name: COLUMN sgc_tbl_cliente.direccion; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.direccion IS 'Dirección domiciliaria del cliente.';


--
-- Name: COLUMN sgc_tbl_cliente.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_cliente.estado IS 'Estado lógico del cliente (true = activo, false = inactivo).';


--
-- Name: sgc_tbl_compra; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_compra (
    id_compra uuid DEFAULT gen_random_uuid() NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    total numeric(10,2) DEFAULT 0 NOT NULL,
    id_proveedor uuid NOT NULL,
    id_empleado uuid NOT NULL,
    numero_factura character varying(30) NOT NULL,
    estado character varying(15) NOT NULL,
    CONSTRAINT chk_sgc_tbl_compra_estado CHECK (((estado)::text = ANY ((ARRAY['PENDIENTE'::character varying, 'COMPLETADA'::character varying, 'ANULADA'::character varying])::text[]))),
    CONSTRAINT chk_sgc_tbl_compra_total CHECK ((total >= (0)::numeric))
);


--
-- Name: TABLE sgc_tbl_compra; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_compra IS 'Guarda el encabezado o registro general de las compras realizadas a proveedores.';


--
-- Name: COLUMN sgc_tbl_compra.id_compra; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.id_compra IS 'Identificador único (UUID) de la compra.';


--
-- Name: COLUMN sgc_tbl_compra.fecha; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.fecha IS 'Fecha en la que se realizó la compra.';


--
-- Name: COLUMN sgc_tbl_compra.total; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.total IS 'Valor total monetario de la compra.';


--
-- Name: COLUMN sgc_tbl_compra.id_proveedor; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.id_proveedor IS 'Clave foránea que referencia al proveedor (sgc_tbl_proveedor).';


--
-- Name: COLUMN sgc_tbl_compra.id_empleado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.id_empleado IS 'Clave foránea que referencia al empleado que registró la compra (sgc_tbl_empleado).';


--
-- Name: COLUMN sgc_tbl_compra.numero_factura; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.numero_factura IS 'Número de factura o comprobante emitido por el proveedor.';


--
-- Name: COLUMN sgc_tbl_compra.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_compra.estado IS 'Estado actual de la compra (ej. pendiente, completada, anulada).';


--
-- Name: sgc_tbl_detallecompra; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_detallecompra (
    id_det_compra uuid DEFAULT gen_random_uuid() NOT NULL,
    id_compra uuid NOT NULL,
    id_producto uuid NOT NULL,
    cantidad integer NOT NULL,
    costo_unitario numeric(10,2) NOT NULL,
    subtotal numeric(10,2) GENERATED ALWAYS AS (((cantidad)::numeric * costo_unitario)) STORED,
    CONSTRAINT chk_sgc_tbl_detallecompra_cantidad CHECK ((cantidad > 0)),
    CONSTRAINT chk_sgc_tbl_detallecompra_costo_unitario CHECK ((costo_unitario > (0)::numeric))
);


--
-- Name: TABLE sgc_tbl_detallecompra; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_detallecompra IS 'Contiene el desglose de los productos, cantidades y costos de cada compra.';


--
-- Name: COLUMN sgc_tbl_detallecompra.id_det_compra; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detallecompra.id_det_compra IS 'Identificador único (UUID) del detalle de compra.';


--
-- Name: COLUMN sgc_tbl_detallecompra.id_compra; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detallecompra.id_compra IS 'Clave foránea que referencia al encabezado de la compra (sgc_tbl_compra).';


--
-- Name: COLUMN sgc_tbl_detallecompra.id_producto; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detallecompra.id_producto IS 'Clave foránea que referencia al producto adquirido (sgc_tbl_producto).';


--
-- Name: COLUMN sgc_tbl_detallecompra.cantidad; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detallecompra.cantidad IS 'Cantidad de unidades compradas del producto.';


--
-- Name: COLUMN sgc_tbl_detallecompra.costo_unitario; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detallecompra.costo_unitario IS 'Costo unitario de adquisición del producto.';


--
-- Name: COLUMN sgc_tbl_detallecompra.subtotal; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detallecompra.subtotal IS 'Subtotal calculado de la línea (cantidad * costo_unitario).';


--
-- Name: sgc_tbl_detalleventa; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_detalleventa (
    id_det_venta uuid DEFAULT gen_random_uuid() NOT NULL,
    id_venta uuid NOT NULL,
    id_producto uuid NOT NULL,
    cantidad integer NOT NULL,
    precio_unitario numeric(10,2) NOT NULL,
    subtotal numeric(10,2) GENERATED ALWAYS AS (((cantidad)::numeric * precio_unitario)) STORED,
    CONSTRAINT chk_sgc_tbl_detalleventa_cantidad CHECK ((cantidad > 0)),
    CONSTRAINT chk_sgc_tbl_detalleventa_precio_unitario CHECK ((precio_unitario > (0)::numeric))
);


--
-- Name: TABLE sgc_tbl_detalleventa; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_detalleventa IS 'Contiene el desglose de los productos, cantidades y precios de cada venta.';


--
-- Name: COLUMN sgc_tbl_detalleventa.id_det_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detalleventa.id_det_venta IS 'Identificador único (UUID) del detalle de venta.';


--
-- Name: COLUMN sgc_tbl_detalleventa.id_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detalleventa.id_venta IS 'Clave foránea que referencia al encabezado de la venta (sgc_tbl_venta).';


--
-- Name: COLUMN sgc_tbl_detalleventa.id_producto; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detalleventa.id_producto IS 'Clave foránea que referencia al producto vendido (sgc_tbl_producto).';


--
-- Name: COLUMN sgc_tbl_detalleventa.cantidad; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detalleventa.cantidad IS 'Cantidad de unidades vendidas del producto.';


--
-- Name: COLUMN sgc_tbl_detalleventa.precio_unitario; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detalleventa.precio_unitario IS 'Precio unitario de venta del producto al momento de la transacción.';


--
-- Name: COLUMN sgc_tbl_detalleventa.subtotal; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_detalleventa.subtotal IS 'Subtotal calculado de la línea (cantidad * precio_unitario).';


--
-- Name: sgc_tbl_empleado; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_empleado (
    id_empleado uuid DEFAULT gen_random_uuid() NOT NULL,
    cedula character(10) NOT NULL,
    nombre character varying(150) NOT NULL,
    correo character varying(150) NOT NULL,
    cargo character varying(100) NOT NULL,
    salario numeric(10,2) NOT NULL,
    fecha_contrato date DEFAULT CURRENT_DATE NOT NULL,
    estado boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_sgc_tbl_empleado_cedula CHECK ((cedula ~ '^[0-9]{10}$'::text)),
    CONSTRAINT chk_sgc_tbl_empleado_salario CHECK ((salario > (0)::numeric))
);


--
-- Name: TABLE sgc_tbl_empleado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_empleado IS 'Almacena los datos de los empleados del sistema o negocio.';


--
-- Name: COLUMN sgc_tbl_empleado.id_empleado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.id_empleado IS 'Identificador único (UUID) del empleado.';


--
-- Name: COLUMN sgc_tbl_empleado.cedula; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.cedula IS 'Número de cédula de identidad del empleado (10 dígitos).';


--
-- Name: COLUMN sgc_tbl_empleado.nombre; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.nombre IS 'Nombre completo del empleado.';


--
-- Name: COLUMN sgc_tbl_empleado.correo; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.correo IS 'Correo electrónico laboral o de contacto del empleado.';


--
-- Name: COLUMN sgc_tbl_empleado.cargo; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.cargo IS 'Puesto o rol que desempeña el empleado en el negocio.';


--
-- Name: COLUMN sgc_tbl_empleado.salario; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.salario IS 'Salario o remuneración mensual del empleado.';


--
-- Name: COLUMN sgc_tbl_empleado.fecha_contrato; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_empleado.fecha_contrato IS 'Fecha de inicio del contrato o ingreso del empleado.';


--
-- Name: sgc_tbl_pago; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_pago (
    id_pago uuid DEFAULT gen_random_uuid() NOT NULL,
    id_venta uuid NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    monto numeric(10,2) NOT NULL,
    metodo_pago character varying(20) NOT NULL,
    referencia character varying(300) NOT NULL,
    estado character varying(20) DEFAULT 'CONFIRMADO'::character varying NOT NULL,
    CONSTRAINT chk_sgc_tbl_pago_estado CHECK (((estado)::text = ANY ((ARRAY['PENDIENTE'::character varying, 'CONFIRMADO'::character varying, 'ANULADO'::character varying])::text[]))),
    CONSTRAINT chk_sgc_tbl_pago_monto CHECK ((monto > (0)::numeric))
);


--
-- Name: TABLE sgc_tbl_pago; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_pago IS 'Registra los pagos efectuados o recibidos asociados a las transacciones.';


--
-- Name: COLUMN sgc_tbl_pago.id_pago; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.id_pago IS 'Identificador único (UUID) del pago.';


--
-- Name: COLUMN sgc_tbl_pago.id_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.id_venta IS 'Clave foránea que referencia a la venta asociada al pago (sgc_tbl_venta).';


--
-- Name: COLUMN sgc_tbl_pago.fecha; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.fecha IS 'Fecha en la que se registró el pago.';


--
-- Name: COLUMN sgc_tbl_pago.monto; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.monto IS 'Monto o valor económico pagado.';


--
-- Name: COLUMN sgc_tbl_pago.metodo_pago; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.metodo_pago IS 'Medio utilizado para el pago (ej. efectivo, transferencia, tarjeta).';


--
-- Name: COLUMN sgc_tbl_pago.referencia; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.referencia IS 'Número de comprobante, recibo o referencia de la transacción.';


--
-- Name: COLUMN sgc_tbl_pago.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_pago.estado IS 'Estado actual del pago (ej. completado, pendiente, rechazado).';


--
-- Name: sgc_tbl_producto; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_producto (
    id_producto uuid DEFAULT gen_random_uuid() NOT NULL,
    id_categoria uuid NOT NULL,
    codigo character varying(20) NOT NULL,
    nombre character varying(150) NOT NULL,
    descripcion text,
    precio numeric(10,2) NOT NULL,
    stock integer DEFAULT 0 NOT NULL,
    estado boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_sgc_tbl_producto_precio CHECK ((precio > (0)::numeric)),
    CONSTRAINT chk_sgc_tbl_producto_stock CHECK ((stock >= 0))
);


--
-- Name: TABLE sgc_tbl_producto; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_producto IS 'Catálogo de productos disponibles con su información general.';


--
-- Name: COLUMN sgc_tbl_producto.id_producto; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.id_producto IS 'Identificador único (UUID) del producto.';


--
-- Name: COLUMN sgc_tbl_producto.id_categoria; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.id_categoria IS 'Clave foránea que referencia a la categoría del producto (sgc_tbl_categoria).';


--
-- Name: COLUMN sgc_tbl_producto.codigo; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.codigo IS 'Código interno o código de barras del producto.';


--
-- Name: COLUMN sgc_tbl_producto.nombre; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.nombre IS 'Nombre comercial del producto.';


--
-- Name: COLUMN sgc_tbl_producto.descripcion; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.descripcion IS 'Descripción o características detalladas del producto.';


--
-- Name: COLUMN sgc_tbl_producto.precio; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.precio IS 'Precio actual de venta al público del producto.';


--
-- Name: COLUMN sgc_tbl_producto.stock; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.stock IS 'Cantidad de unidades disponibles en inventario.';


--
-- Name: COLUMN sgc_tbl_producto.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_producto.estado IS 'Estado lógico del producto (true = activo, false = inactivo).';


--
-- Name: sgc_tbl_proveedor; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_proveedor (
    id_proveedor uuid DEFAULT gen_random_uuid() NOT NULL,
    ruc character(13) NOT NULL,
    razon_social character varying(150) NOT NULL,
    correo character varying(150) NOT NULL,
    telefono character(10),
    direccion character varying(200),
    estado boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_sgc_tbl_proveedor_ruc CHECK ((ruc ~ '^[0-9]{13}$'::text))
);


--
-- Name: TABLE sgc_tbl_proveedor; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_proveedor IS 'Almacena la información de contacto y datos fiscales de los proveedores.';


--
-- Name: COLUMN sgc_tbl_proveedor.id_proveedor; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.id_proveedor IS 'Identificador único (UUID) del proveedor.';


--
-- Name: COLUMN sgc_tbl_proveedor.ruc; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.ruc IS 'Número de Registro Único de Contribuyentes (RUC) del proveedor (13 dígitos).';


--
-- Name: COLUMN sgc_tbl_proveedor.razon_social; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.razon_social IS 'Nombre comercial o razón social del proveedor.';


--
-- Name: COLUMN sgc_tbl_proveedor.correo; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.correo IS 'Dirección de correo electrónico de contacto del proveedor.';


--
-- Name: COLUMN sgc_tbl_proveedor.telefono; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.telefono IS 'Número de teléfono o celular de contacto del proveedor (10 dígitos).';


--
-- Name: COLUMN sgc_tbl_proveedor.direccion; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.direccion IS 'Dirección física o fiscal del proveedor.';


--
-- Name: COLUMN sgc_tbl_proveedor.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_proveedor.estado IS 'Estado lógico del proveedor (true = activo, false = inactivo).';


--
-- Name: sgc_tbl_venta; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sgc_tbl_venta (
    id_venta uuid DEFAULT gen_random_uuid() NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    total numeric(10,2) DEFAULT 0 NOT NULL,
    id_cliente uuid NOT NULL,
    id_empleado uuid NOT NULL,
    numero_factura character varying(30) NOT NULL,
    estado character varying(15) NOT NULL,
    CONSTRAINT chk_sgc_tbl_venta_estado CHECK (((estado)::text = ANY ((ARRAY['PENDIENTE'::character varying, 'COMPLETADA'::character varying, 'ANULADA'::character varying])::text[]))),
    CONSTRAINT chk_sgc_tbl_venta_total CHECK ((total >= (0)::numeric))
);


--
-- Name: TABLE sgc_tbl_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.sgc_tbl_venta IS 'Guarda el encabezado o registro general de las ventas realizadas a clientes.';


--
-- Name: COLUMN sgc_tbl_venta.id_venta; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.id_venta IS 'Identificador único (UUID) de la venta.';


--
-- Name: COLUMN sgc_tbl_venta.fecha; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.fecha IS 'Fecha en la que se efectuó la venta.';


--
-- Name: COLUMN sgc_tbl_venta.total; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.total IS 'Valor total monetario de la venta.';


--
-- Name: COLUMN sgc_tbl_venta.id_cliente; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.id_cliente IS 'Clave foránea que referencia al cliente que realiza la compra (sgc_tbl_cliente).';


--
-- Name: COLUMN sgc_tbl_venta.id_empleado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.id_empleado IS 'Clave foránea que referencia al empleado que realizó la venta (sgc_tbl_empleado).';


--
-- Name: COLUMN sgc_tbl_venta.numero_factura; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.numero_factura IS 'Número de factura o comprobante emitido al cliente.';


--
-- Name: COLUMN sgc_tbl_venta.estado; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.sgc_tbl_venta.estado IS 'Estado actual de la venta (ej. pagada, pendiente, anulada).';


--
-- Data for Name: sgc_tbl_auditoria_venta; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_auditoria_venta (id_auditoria, id_venta, operacion, fecha_hora, usuario_bd, datos_anteriores, datos_nuevos) FROM stdin;
54636f07-221b-4312-8750-8161c0445946	827ff067-0b77-4575-9388-4a309296b951	INSERT	2026-12-27 23:05:48.541547	postgres	\N	{"fecha": "2026-12-27", "total": 0.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}
7f629a0c-776f-4713-b49c-97b597f83d3b	827ff067-0b77-4575-9388-4a309296b951	UPDATE	2026-12-27 23:05:48.541547	postgres	{"fecha": "2026-12-27", "total": 0.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}	{"fecha": "2026-12-27", "total": 1500.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}
a76bba88-d89b-43df-91c9-4ac9987a90e9	827ff067-0b77-4575-9388-4a309296b951	UPDATE	2026-12-27 23:05:48.541547	postgres	{"fecha": "2026-12-27", "total": 1500.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}	{"fecha": "2026-12-27", "total": 1565.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}
\.


--
-- Data for Name: sgc_tbl_categoria; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_categoria (id_categoria, nombre, descripcion, estado) FROM stdin;
0aff4a2e-4093-4d77-8017-15e96c4a4831	Motor	Repuestos y componentes principales del sistema de motor.	t
81d87dd7-61e9-4b80-a69e-2f560fcdd6c6	Suspensión	Amortiguadores, espirales y componentes del sistema de suspensión.	t
d88e0f45-9d9c-454e-a83d-f00f01bf96a5	Filtros	Filtros de aceite, aire, combustible y cabina.	t
1607a5f5-04ee-401d-ab7a-1ff2e6aa5503	Frenos	Pastillas, discos, zapatas y componentes del sistema de frenado.	t
4cfd1f31-663a-419b-ba9b-fdc11b3bf801	Sistema Eléctrico	Alternadores, arrancadores, baterías y componentes eléctricos.	t
\.


--
-- Data for Name: sgc_tbl_cliente; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_cliente (id_cliente, cedula, nombre, correo, telefono, direccion, estado) FROM stdin;
06da8c33-eac5-4e66-8f2b-64b240746403	1712345678	Juan Carlos Pérez	juan.perez@email.com	0991234567	Av. Amazonas N34-12, Quito	t
b99cf963-c8ce-4ce5-9391-9dac9cc7d7f3	0923456789	María Fernanda López	maria.lopez@email.com	0987654321	Cdla. Kennedy Norte, Guayaquil	t
a5fc1e4b-28af-430e-9a4d-e03b7f6ae622	2101234567	Carlos Andrés Zambrano	carlos.zambrano@email.com	0961122334	Av. Quito y 20 de Junio, Nueva Loja	t
82326228-3526-4529-bfcb-3e978590ae7f	0102345678	Ana Lucía Torres	ana.torres@email.com	0954433221	Calle Larga 4-56, Cuenca	t
0aa34f74-8495-46f6-aa18-dd76ceb98ac8	1723456789	Luis Fernando Gómez	luis.gomez@email.com	0979988776	Av. 6 de Diciembre, Quito	t
\.


--
-- Data for Name: sgc_tbl_compra; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) FROM stdin;
73842e47-3e75-4526-b343-7cccf73a60e5	2026-11-05	2900.00	b11498ce-bc32-4c55-b4e9-c904c600f157	d90b9c13-2645-4860-9a92-19e551ef52a5	001-001-00000101	COMPLETADA
deef4a90-cda2-444c-acd9-23d87838478a	2026-11-12	1000.00	a8a76cfa-1cc2-4718-ab09-17f500897a44	d90b9c13-2645-4860-9a92-19e551ef52a5	001-002-00000202	COMPLETADA
9f6bbf45-38ba-4df0-82f7-1b2663eaafdc	2026-11-20	160.00	e1556eb4-43ae-438e-b6a5-174bfe3b7194	1e576ef4-70c6-4245-b695-778e14d0b34e	002-001-00000303	COMPLETADA
4cd3f13f-9f6c-4d43-bfb4-c144e5f640ad	2026-12-02	450.00	63ee0ec5-69ef-4dff-8b19-1e5bf0fcd40d	d90b9c13-2645-4860-9a92-19e551ef52a5	001-001-00000404	PENDIENTE
2ef8fc10-c6bd-4aac-a1be-bbb03f5bb204	2026-12-10	800.00	61a9c896-83b6-4dd5-ac63-b1e5daa21bc4	1e576ef4-70c6-4245-b695-778e14d0b34e	003-001-00000505	COMPLETADA
81740f1b-3b02-4124-adb9-60d154dcf9e0	2026-12-27	217.00	b11498ce-bc32-4c55-b4e9-c904c600f157	1e576ef4-70c6-4245-b695-778e14d0b34e	001-001-0090	COMPLETADA
54fe0a85-264c-406f-bb20-c8eb69ea46bd	2026-12-27	1940.00	b11498ce-bc32-4c55-b4e9-c904c600f157	d90b9c13-2645-4860-9a92-19e551ef52a5	001-001-00000999	COMPLETADA
\.


--
-- Data for Name: sgc_tbl_detallecompra; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) FROM stdin;
31834876-4b3b-4925-b3a4-53c02fa7f91c	73842e47-3e75-4526-b343-7cccf73a60e5	09caf99b-03dc-45ad-b73d-930351627d88	5	580.00
6c8b0820-8116-4003-bc03-73a506bab5c1	deef4a90-cda2-444c-acd9-23d87838478a	735ed22b-ddd2-4fb5-84b0-cd599afcec4f	10	100.00
5d6539c7-3760-4c0b-a007-da55571017d5	9f6bbf45-38ba-4df0-82f7-1b2663eaafdc	7878dabd-79b8-4f73-b028-fa6c03517e30	50	3.20
b1307cf1-4f89-4b1a-88ce-5a1ba33c9664	4cd3f13f-9f6c-4d43-bfb4-c144e5f640ad	c6372770-9c64-440f-a1e5-61d62291275b	10	45.00
38dbe0d3-782e-4131-9055-5c697724add9	2ef8fc10-c6bd-4aac-a1be-bbb03f5bb204	a667fce0-dae9-40f5-b427-b77fe75468e8	5	160.00
1749f2b0-efed-4b9e-9399-3cbe161017f8	81740f1b-3b02-4124-adb9-60d154dcf9e0	09caf99b-03dc-45ad-b73d-930351627d88	10	5.45
58104f7f-b216-465a-9caf-1dc7143637ec	81740f1b-3b02-4124-adb9-60d154dcf9e0	735ed22b-ddd2-4fb5-84b0-cd599afcec4f	5	8.50
15c459b2-9918-4b65-b0dd-4e32207ff3dd	81740f1b-3b02-4124-adb9-60d154dcf9e0	7878dabd-79b8-4f73-b028-fa6c03517e30	12	10.00
380088ab-5170-4678-a05c-23547581409f	54fe0a85-264c-406f-bb20-c8eb69ea46bd	09caf99b-03dc-45ad-b73d-930351627d88	3	580.00
13ba98ca-d15b-4771-87eb-616b7c59d6e0	54fe0a85-264c-406f-bb20-c8eb69ea46bd	735ed22b-ddd2-4fb5-84b0-cd599afcec4f	2	100.00
\.


--
-- Data for Name: sgc_tbl_detalleventa; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) FROM stdin;
901e7992-663d-4374-b3ed-44204ae1b94a	bfd23588-37d3-4b29-82b5-97843ddb024d	09caf99b-03dc-45ad-b73d-930351627d88	1	750.00
c0bdd0f0-6648-4b8c-adee-cd2bc7fb6639	f721d0e8-472b-4607-aa43-66059cf5e1b9	735ed22b-ddd2-4fb5-84b0-cd599afcec4f	2	145.00
6b279d85-e948-4767-97b7-1bee982be950	2041654f-6b67-44e6-a297-368e22a154f4	7878dabd-79b8-4f73-b028-fa6c03517e30	10	4.50
32dabed9-8ca2-4ad9-b111-d4227449e992	53fdcc3f-f48a-45e8-88d8-4ea629962cee	c6372770-9c64-440f-a1e5-61d62291275b	2	65.00
48eb9ad4-1d96-4f02-8ae5-e008563fbfeb	d6fc56d2-c92f-4bba-b743-4ca47d8c5dce	a667fce0-dae9-40f5-b427-b77fe75468e8	1	210.00
0475c639-b6b5-43de-a7c5-401b8bae3279	827ff067-0b77-4575-9388-4a309296b951	09caf99b-03dc-45ad-b73d-930351627d88	2	750.00
1d20a341-ea1e-437e-b6b9-8cc99604bea0	827ff067-0b77-4575-9388-4a309296b951	c6372770-9c64-440f-a1e5-61d62291275b	1	65.00
\.


--
-- Data for Name: sgc_tbl_empleado; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_empleado (id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato, estado) FROM stdin;
1e576ef4-70c6-4245-b695-778e14d0b34e	1709876543	Roberto Carlos Silva	roberto.silva@empresa.com	Gerente General	1800.00	2022-01-15	t
d90b9c13-2645-4860-9a92-19e551ef52a5	0918765432	Elena Sofía Morales	elena.morales@empresa.com	Jefa de Compras	1200.00	2023-03-10	t
8be5ca71-ea44-4dd8-8799-fa48ce79123b	2109876543	Diego Armando Vera	diego.vera@empresa.com	Vendedor	650.00	2024-05-01	t
6e6b7909-1a74-4d51-9e65-f25b4b309d94	1718765432	Sofía Alejandra Castro	sofia.castro@empresa.com	Vendedora	650.00	2024-06-15	t
70bdc4dd-353f-4564-ba3a-310e1a93811c	0109876543	Miguel Ángel Ríos	miguel.rios@empresa.com	Cajero	580.00	2025-02-01	t
\.


--
-- Data for Name: sgc_tbl_pago; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_pago (id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) FROM stdin;
9b3c1716-16d4-4921-98b0-670b0206d29e	bfd23588-37d3-4b29-82b5-97843ddb024d	2026-12-01	750.00	TRANSFERENCIA	TRANSF-BP-8849201	CONFIRMADO
10743939-29e2-48aa-9bc7-d61c73c910bb	f721d0e8-472b-4607-aa43-66059cf5e1b9	2026-12-05	290.00	TARJETA	VOUCHER-VISA-4410	CONFIRMADO
81f3e205-bf84-42a2-bbf5-767974e4c891	2041654f-6b67-44e6-a297-368e22a154f4	2026-12-11	45.00	EFECTIVO	CAJA-PRINCIPAL-003	CONFIRMADO
dff9140a-4168-4608-87cd-dfa40854222a	53fdcc3f-f48a-45e8-88d8-4ea629962cee	2026-12-15	130.00	TRANSFERENCIA	TRANSF-BG-9930112	CONFIRMADO
a4dfd6ac-ab2c-4069-9006-be5e12560ef2	d6fc56d2-c92f-4bba-b743-4ca47d8c5dce	2026-12-20	210.00	TARJETA	VOUCHER-MC-7721	CONFIRMADO
\.


--
-- Data for Name: sgc_tbl_producto; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_producto (id_producto, id_categoria, codigo, nombre, descripcion, precio, stock, estado) FROM stdin;
735ed22b-ddd2-4fb5-84b0-cd599afcec4f	81d87dd7-61e9-4b80-a69e-2f560fcdd6c6	SUS-001	Par de Amortiguadores Delanteros	Amortiguadores hidráulicos a gas con base reforzada para sedán/SUV	145.00	22	t
7878dabd-79b8-4f73-b028-fa6c03517e30	d88e0f45-9d9c-454e-a83d-f00f01bf96a5	FIL-001	Filtro de Aceite Roscado	Filtro de aceite estándar con válvula antirretorno	4.50	100	t
a667fce0-dae9-40f5-b427-b77fe75468e8	4cfd1f31-663a-419b-ba9b-fdc11b3bf801	ELE-001	Alternador 12V 120A	Alternador automotriz con regulador integrado y polea de 6 canales	210.00	10	t
09caf99b-03dc-45ad-b73d-930351627d88	0aff4a2e-4093-4d77-8017-15e96c4a4831	MOT-001	Turbocompresor OEM 2.0L	Turbocompresor de geometría fija para motor 2.0L gasolina/diésel	750.00	16	t
c6372770-9c64-440f-a1e5-61d62291275b	1607a5f5-04ee-401d-ab7a-1ff2e6aa5503	FRE-001	Juego de Pastillas de Freno	Pastillas delanteras cerámicas de bajo ruido y alta duración	65.00	24	t
\.


--
-- Data for Name: sgc_tbl_proveedor; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_proveedor (id_proveedor, ruc, razon_social, correo, telefono, direccion, estado) FROM stdin;
b11498ce-bc32-4c55-b4e9-c904c600f157	1790012345001	Importadora AutoPartes S.A.	ventas@importadoraautopartes.com	0224567890	Av. de los Shyris, Quito	t
a8a76cfa-1cc2-4718-ab09-17f500897a44	0991122334001	Distribuidora Motriz del Pacífico Cía. Ltda.	contacto@motrizpacifico.com	0425678901	Av. Juan Tanca Marengo, Guayaquil	t
e1556eb4-43ae-438e-b6a5-174bfe3b7194	1792233445001	Filtros y Lubricantes Ecuador S.A.	pedidos@filtrosec.com	0223456789	Av. Patria, Quito	t
63ee0ec5-69ef-4dff-8b19-1e5bf0fcd40d	0193344556001	Repuestos Andinos S.A.	info@repuestosandinos.com	0728901234	Av. Remigio Crespo, Cuenca	t
61a9c896-83b6-4dd5-ac63-b1e5daa21bc4	2194455667001	Mayorista Automotriz del Oriente	ventas@auto-oriente.com	0628301234	Av. Aguarico, Nueva Loja	t
\.


--
-- Data for Name: sgc_tbl_venta; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) FROM stdin;
bfd23588-37d3-4b29-82b5-97843ddb024d	2026-12-01	750.00	06da8c33-eac5-4e66-8f2b-64b240746403	8be5ca71-ea44-4dd8-8799-fa48ce79123b	001-001-00000001	COMPLETADA
f721d0e8-472b-4607-aa43-66059cf5e1b9	2026-12-05	290.00	b99cf963-c8ce-4ce5-9391-9dac9cc7d7f3	6e6b7909-1a74-4d51-9e65-f25b4b309d94	001-001-00000002	COMPLETADA
2041654f-6b67-44e6-a297-368e22a154f4	2026-12-11	45.00	a5fc1e4b-28af-430e-9a4d-e03b7f6ae622	8be5ca71-ea44-4dd8-8799-fa48ce79123b	001-001-00000003	COMPLETADA
53fdcc3f-f48a-45e8-88d8-4ea629962cee	2026-12-15	130.00	82326228-3526-4529-bfcb-3e978590ae7f	6e6b7909-1a74-4d51-9e65-f25b4b309d94	001-001-00000004	COMPLETADA
d6fc56d2-c92f-4bba-b743-4ca47d8c5dce	2026-12-20	210.00	0aa34f74-8495-46f6-aa18-dd76ceb98ac8	70bdc4dd-353f-4564-ba3a-310e1a93811c	001-001-00000005	COMPLETADA
827ff067-0b77-4575-9388-4a309296b951	2026-12-27	1565.00	06da8c33-eac5-4e66-8f2b-64b240746403	8be5ca71-ea44-4dd8-8799-fa48ce79123b	001-001-00000100	COMPLETADA
\.


--
-- Name: sgc_tbl_auditoria_venta sgc_tbl_auditoria_venta_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_auditoria_venta
    ADD CONSTRAINT sgc_tbl_auditoria_venta_pkey PRIMARY KEY (id_auditoria);


--
-- Name: sgc_tbl_categoria sgc_tbl_categoria_nombre_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_categoria
    ADD CONSTRAINT sgc_tbl_categoria_nombre_key UNIQUE (nombre);


--
-- Name: sgc_tbl_categoria sgc_tbl_categoria_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_categoria
    ADD CONSTRAINT sgc_tbl_categoria_pkey PRIMARY KEY (id_categoria);


--
-- Name: sgc_tbl_cliente sgc_tbl_cliente_cedula_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_cliente
    ADD CONSTRAINT sgc_tbl_cliente_cedula_key UNIQUE (cedula);


--
-- Name: sgc_tbl_cliente sgc_tbl_cliente_correo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_cliente
    ADD CONSTRAINT sgc_tbl_cliente_correo_key UNIQUE (correo);


--
-- Name: sgc_tbl_cliente sgc_tbl_cliente_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_cliente
    ADD CONSTRAINT sgc_tbl_cliente_pkey PRIMARY KEY (id_cliente);


--
-- Name: sgc_tbl_compra sgc_tbl_compra_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT sgc_tbl_compra_pkey PRIMARY KEY (id_compra);


--
-- Name: sgc_tbl_detallecompra sgc_tbl_detallecompra_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT sgc_tbl_detallecompra_pkey PRIMARY KEY (id_det_compra);


--
-- Name: sgc_tbl_detalleventa sgc_tbl_detalleventa_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT sgc_tbl_detalleventa_pkey PRIMARY KEY (id_det_venta);


--
-- Name: sgc_tbl_empleado sgc_tbl_empleado_cedula_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_empleado
    ADD CONSTRAINT sgc_tbl_empleado_cedula_key UNIQUE (cedula);


--
-- Name: sgc_tbl_empleado sgc_tbl_empleado_correo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_empleado
    ADD CONSTRAINT sgc_tbl_empleado_correo_key UNIQUE (correo);


--
-- Name: sgc_tbl_empleado sgc_tbl_empleado_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_empleado
    ADD CONSTRAINT sgc_tbl_empleado_pkey PRIMARY KEY (id_empleado);


--
-- Name: sgc_tbl_pago sgc_tbl_pago_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_pago
    ADD CONSTRAINT sgc_tbl_pago_pkey PRIMARY KEY (id_pago);


--
-- Name: sgc_tbl_producto sgc_tbl_producto_codigo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_producto
    ADD CONSTRAINT sgc_tbl_producto_codigo_key UNIQUE (codigo);


--
-- Name: sgc_tbl_producto sgc_tbl_producto_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_producto
    ADD CONSTRAINT sgc_tbl_producto_pkey PRIMARY KEY (id_producto);


--
-- Name: sgc_tbl_proveedor sgc_tbl_proveedor_correo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_proveedor
    ADD CONSTRAINT sgc_tbl_proveedor_correo_key UNIQUE (correo);


--
-- Name: sgc_tbl_proveedor sgc_tbl_proveedor_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_proveedor
    ADD CONSTRAINT sgc_tbl_proveedor_pkey PRIMARY KEY (id_proveedor);


--
-- Name: sgc_tbl_proveedor sgc_tbl_proveedor_ruc_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_proveedor
    ADD CONSTRAINT sgc_tbl_proveedor_ruc_key UNIQUE (ruc);


--
-- Name: sgc_tbl_venta sgc_tbl_venta_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_venta
    ADD CONSTRAINT sgc_tbl_venta_pkey PRIMARY KEY (id_venta);


--
-- Name: sgc_tbl_compra uq_sgc_tbl_compra_pf; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT uq_sgc_tbl_compra_pf UNIQUE (id_proveedor, numero_factura);


--
-- Name: sgc_tbl_detallecompra uq_sgc_tbl_detallecompra_ip; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT uq_sgc_tbl_detallecompra_ip UNIQUE (id_compra, id_producto);


--
-- Name: sgc_tbl_detalleventa uq_sgc_tbl_detalleventa_ip; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT uq_sgc_tbl_detalleventa_ip UNIQUE (id_venta, id_producto);


--
-- Name: sgc_tbl_compra trg_sgc_compra_cambio_estado_stock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_compra_cambio_estado_stock AFTER UPDATE OF estado ON public.sgc_tbl_compra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_compra_cambio_estado_stock();


--
-- Name: sgc_tbl_detallecompra trg_sgc_detallecompra_stock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_detallecompra_stock BEFORE INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detallecompra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detallecompra_stock();


--
-- Name: sgc_tbl_detallecompra trg_sgc_detallecompra_total; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_detallecompra_total AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detallecompra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detallecompra_total();


--
-- Name: sgc_tbl_detalleventa trg_sgc_detalleventa_stock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_detalleventa_stock BEFORE INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detalleventa FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detalleventa_stock();


--
-- Name: sgc_tbl_detalleventa trg_sgc_detalleventa_total; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_detalleventa_total AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detalleventa FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detalleventa_total();


--
-- Name: sgc_tbl_pago trg_sgc_pago_validar_saldo; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_pago_validar_saldo BEFORE INSERT OR UPDATE ON public.sgc_tbl_pago FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_pago_validar_saldo();


--
-- Name: sgc_tbl_venta trg_sgc_venta_auditoria; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_venta_auditoria AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_venta FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_venta_auditoria();


--
-- Name: sgc_tbl_venta trg_sgc_venta_cambio_estado_stock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sgc_venta_cambio_estado_stock AFTER UPDATE OF estado ON public.sgc_tbl_venta FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_venta_cambio_estado_stock();


--
-- Name: sgc_tbl_compra fk_sgc_tbl_compra_sgc_tbl_empleado; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT fk_sgc_tbl_compra_sgc_tbl_empleado FOREIGN KEY (id_empleado) REFERENCES public.sgc_tbl_empleado(id_empleado) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_compra fk_sgc_tbl_compra_sgc_tbl_proveedor; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT fk_sgc_tbl_compra_sgc_tbl_proveedor FOREIGN KEY (id_proveedor) REFERENCES public.sgc_tbl_proveedor(id_proveedor) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_detallecompra fk_sgc_tbl_detallecompra_sgc_tbl_compra; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT fk_sgc_tbl_detallecompra_sgc_tbl_compra FOREIGN KEY (id_compra) REFERENCES public.sgc_tbl_compra(id_compra) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_detallecompra fk_sgc_tbl_detallecompra_sgc_tbl_producto; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT fk_sgc_tbl_detallecompra_sgc_tbl_producto FOREIGN KEY (id_producto) REFERENCES public.sgc_tbl_producto(id_producto) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_detalleventa fk_sgc_tbl_detalleventa_sgc_tbl_producto; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT fk_sgc_tbl_detalleventa_sgc_tbl_producto FOREIGN KEY (id_producto) REFERENCES public.sgc_tbl_producto(id_producto) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_detalleventa fk_sgc_tbl_detalleventa_sgc_tbl_venta; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT fk_sgc_tbl_detalleventa_sgc_tbl_venta FOREIGN KEY (id_venta) REFERENCES public.sgc_tbl_venta(id_venta) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_pago fk_sgc_tbl_pago_sgc_tbl_venta; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_pago
    ADD CONSTRAINT fk_sgc_tbl_pago_sgc_tbl_venta FOREIGN KEY (id_venta) REFERENCES public.sgc_tbl_venta(id_venta) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_producto fk_sgc_tbl_producto_sgc_tbl_categoria; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_producto
    ADD CONSTRAINT fk_sgc_tbl_producto_sgc_tbl_categoria FOREIGN KEY (id_categoria) REFERENCES public.sgc_tbl_categoria(id_categoria) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_venta fk_sgc_tbl_venta_sgc_tbl_cliente; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_venta
    ADD CONSTRAINT fk_sgc_tbl_venta_sgc_tbl_cliente FOREIGN KEY (id_cliente) REFERENCES public.sgc_tbl_cliente(id_cliente) ON DELETE RESTRICT;


--
-- Name: sgc_tbl_venta fk_sgc_tbl_venta_sgc_tbl_empleado; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sgc_tbl_venta
    ADD CONSTRAINT fk_sgc_tbl_venta_sgc_tbl_empleado FOREIGN KEY (id_empleado) REFERENCES public.sgc_tbl_empleado(id_empleado) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--

\unrestrict NHyxENFbhcKJymRscZXpwd5SW0rQplnBP4209mW6ES6zcvCZscABlx9BeDEo64Q

