-- Funciones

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

-- Procedimientos almacenados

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

-- Triggers

CREATE TRIGGER trg_sgc_detallecompra_stock BEFORE INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detallecompra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detallecompra_stock();

CREATE TRIGGER trg_sgc_detallecompra_total AFTER INSERT OR DELETE OR UPDATE ON public.sgc_tbl_detallecompra FOR EACH ROW EXECUTE FUNCTION public.fn_trg_sgc_detallecompra_total();

-- Comentarios

COMMENT ON FUNCTION public.fn_sgc_calcular_total_compra(input_id_compra uuid) IS 'Calcula el valor total de una compra sumando el subtotal de todos sus detalles.';
