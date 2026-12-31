-- ============================================================================
-- BASE DE DATOS: db_repuestos_automotrices
-- SCRIPT 1: CREACIÓN DE TABLAS, RESTRICCIONES, COMENTARIOS Y DATOS INICIALES
-- Motor: PostgreSQL 17 (esquema public)
-- NOTA: Ejecutar primero este script y luego 02_funciones_procedimientos_triggers.sql
-- ============================================================================

SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SET check_function_bodies = false;


-- --- EXTENSIÓN UUID ---

CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA public;

COMMENT ON EXTENSION "uuid-ossp" IS 'generate universally unique identifiers (UUIDs)';

-- --- TABLAS Y COMENTARIOS ---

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

COMMENT ON TABLE public.sgc_tbl_auditoria_venta IS 'Historial de auditoría de inserciones, modificaciones y eliminaciones sobre sgc_tbl_venta.';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.id_auditoria IS 'Identificador único del registro de auditoría.';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.id_venta IS 'Identificador de la venta afectada (sin FK para conservar el historial ante eliminaciones).';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.operacion IS 'Tipo de operación DML ejecutada (INSERT, UPDATE o DELETE).';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.fecha_hora IS 'Fecha y hora exacta en que se ejecutó la operación.';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.usuario_bd IS 'Usuario de PostgreSQL que ejecutó la operación.';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.datos_anteriores IS 'Estado de la fila antes de la modificación o eliminación (formato JSONB).';

COMMENT ON COLUMN public.sgc_tbl_auditoria_venta.datos_nuevos IS 'Estado de la fila después de la inserción o modificación (formato JSONB).';

CREATE TABLE public.sgc_tbl_categoria (
    id_categoria uuid DEFAULT gen_random_uuid() NOT NULL,
    nombre character varying(150) NOT NULL,
    descripcion text,
    estado boolean DEFAULT true NOT NULL
);

COMMENT ON TABLE public.sgc_tbl_categoria IS 'Almacena las categorías para clasificar los productos.';

COMMENT ON COLUMN public.sgc_tbl_categoria.id_categoria IS 'Identificador único (UUID) de la categoría.';

COMMENT ON COLUMN public.sgc_tbl_categoria.nombre IS 'Nombre de la categoría de productos.';

COMMENT ON COLUMN public.sgc_tbl_categoria.descripcion IS 'Descripción detallada de lo que abarca la categoría.';

COMMENT ON COLUMN public.sgc_tbl_categoria.estado IS 'Estado lógico del registro (true = activo, false = inactivo).';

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

COMMENT ON TABLE public.sgc_tbl_cliente IS 'Registra la información personal y de contacto de los clientes.';

COMMENT ON COLUMN public.sgc_tbl_cliente.id_cliente IS 'Identificador único (UUID) del cliente.';

COMMENT ON COLUMN public.sgc_tbl_cliente.cedula IS 'Número de cédula de identidad del cliente (10 dígitos).';

COMMENT ON COLUMN public.sgc_tbl_cliente.nombre IS 'Nombre completo del cliente.';

COMMENT ON COLUMN public.sgc_tbl_cliente.correo IS 'Dirección de correo electrónico de contacto.';

COMMENT ON COLUMN public.sgc_tbl_cliente.telefono IS 'Número de teléfono o celular del cliente (10 dígitos).';

COMMENT ON COLUMN public.sgc_tbl_cliente.direccion IS 'Dirección domiciliaria del cliente.';

COMMENT ON COLUMN public.sgc_tbl_cliente.estado IS 'Estado lógico del cliente (true = activo, false = inactivo).';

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

COMMENT ON TABLE public.sgc_tbl_compra IS 'Guarda el encabezado o registro general de las compras realizadas a proveedores.';

COMMENT ON COLUMN public.sgc_tbl_compra.id_compra IS 'Identificador único (UUID) de la compra.';

COMMENT ON COLUMN public.sgc_tbl_compra.fecha IS 'Fecha en la que se realizó la compra.';

COMMENT ON COLUMN public.sgc_tbl_compra.total IS 'Valor total monetario de la compra.';

COMMENT ON COLUMN public.sgc_tbl_compra.id_proveedor IS 'Clave foránea que referencia al proveedor (sgc_tbl_proveedor).';

COMMENT ON COLUMN public.sgc_tbl_compra.id_empleado IS 'Clave foránea que referencia al empleado que registró la compra (sgc_tbl_empleado).';

COMMENT ON COLUMN public.sgc_tbl_compra.numero_factura IS 'Número de factura o comprobante emitido por el proveedor.';

COMMENT ON COLUMN public.sgc_tbl_compra.estado IS 'Estado actual de la compra (ej. pendiente, completada, anulada).';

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

COMMENT ON TABLE public.sgc_tbl_detallecompra IS 'Contiene el desglose de los productos, cantidades y costos de cada compra.';

COMMENT ON COLUMN public.sgc_tbl_detallecompra.id_det_compra IS 'Identificador único (UUID) del detalle de compra.';

COMMENT ON COLUMN public.sgc_tbl_detallecompra.id_compra IS 'Clave foránea que referencia al encabezado de la compra (sgc_tbl_compra).';

COMMENT ON COLUMN public.sgc_tbl_detallecompra.id_producto IS 'Clave foránea que referencia al producto adquirido (sgc_tbl_producto).';

COMMENT ON COLUMN public.sgc_tbl_detallecompra.cantidad IS 'Cantidad de unidades compradas del producto.';

COMMENT ON COLUMN public.sgc_tbl_detallecompra.costo_unitario IS 'Costo unitario de adquisición del producto.';

COMMENT ON COLUMN public.sgc_tbl_detallecompra.subtotal IS 'Subtotal calculado de la línea (cantidad * costo_unitario).';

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

COMMENT ON TABLE public.sgc_tbl_detalleventa IS 'Contiene el desglose de los productos, cantidades y precios de cada venta.';

COMMENT ON COLUMN public.sgc_tbl_detalleventa.id_det_venta IS 'Identificador único (UUID) del detalle de venta.';

COMMENT ON COLUMN public.sgc_tbl_detalleventa.id_venta IS 'Clave foránea que referencia al encabezado de la venta (sgc_tbl_venta).';

COMMENT ON COLUMN public.sgc_tbl_detalleventa.id_producto IS 'Clave foránea que referencia al producto vendido (sgc_tbl_producto).';

COMMENT ON COLUMN public.sgc_tbl_detalleventa.cantidad IS 'Cantidad de unidades vendidas del producto.';

COMMENT ON COLUMN public.sgc_tbl_detalleventa.precio_unitario IS 'Precio unitario de venta del producto al momento de la transacción.';

COMMENT ON COLUMN public.sgc_tbl_detalleventa.subtotal IS 'Subtotal calculado de la línea (cantidad * precio_unitario).';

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

COMMENT ON TABLE public.sgc_tbl_empleado IS 'Almacena los datos de los empleados del sistema o negocio.';

COMMENT ON COLUMN public.sgc_tbl_empleado.id_empleado IS 'Identificador único (UUID) del empleado.';

COMMENT ON COLUMN public.sgc_tbl_empleado.cedula IS 'Número de cédula de identidad del empleado (10 dígitos).';

COMMENT ON COLUMN public.sgc_tbl_empleado.nombre IS 'Nombre completo del empleado.';

COMMENT ON COLUMN public.sgc_tbl_empleado.correo IS 'Correo electrónico laboral o de contacto del empleado.';

COMMENT ON COLUMN public.sgc_tbl_empleado.cargo IS 'Puesto o rol que desempeña el empleado en el negocio.';

COMMENT ON COLUMN public.sgc_tbl_empleado.salario IS 'Salario o remuneración mensual del empleado.';

COMMENT ON COLUMN public.sgc_tbl_empleado.fecha_contrato IS 'Fecha de inicio del contrato o ingreso del empleado.';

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

COMMENT ON TABLE public.sgc_tbl_pago IS 'Registra los pagos efectuados o recibidos asociados a las transacciones.';

COMMENT ON COLUMN public.sgc_tbl_pago.id_pago IS 'Identificador único (UUID) del pago.';

COMMENT ON COLUMN public.sgc_tbl_pago.id_venta IS 'Clave foránea que referencia a la venta asociada al pago (sgc_tbl_venta).';

COMMENT ON COLUMN public.sgc_tbl_pago.fecha IS 'Fecha en la que se registró el pago.';

COMMENT ON COLUMN public.sgc_tbl_pago.monto IS 'Monto o valor económico pagado.';

COMMENT ON COLUMN public.sgc_tbl_pago.metodo_pago IS 'Medio utilizado para el pago (ej. efectivo, transferencia, tarjeta).';

COMMENT ON COLUMN public.sgc_tbl_pago.referencia IS 'Número de comprobante, recibo o referencia de la transacción.';

COMMENT ON COLUMN public.sgc_tbl_pago.estado IS 'Estado actual del pago (ej. completado, pendiente, rechazado).';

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

COMMENT ON TABLE public.sgc_tbl_producto IS 'Catálogo de productos disponibles con su información general.';

COMMENT ON COLUMN public.sgc_tbl_producto.id_producto IS 'Identificador único (UUID) del producto.';

COMMENT ON COLUMN public.sgc_tbl_producto.id_categoria IS 'Clave foránea que referencia a la categoría del producto (sgc_tbl_categoria).';

COMMENT ON COLUMN public.sgc_tbl_producto.codigo IS 'Código interno o código de barras del producto.';

COMMENT ON COLUMN public.sgc_tbl_producto.nombre IS 'Nombre comercial del producto.';

COMMENT ON COLUMN public.sgc_tbl_producto.descripcion IS 'Descripción o características detalladas del producto.';

COMMENT ON COLUMN public.sgc_tbl_producto.precio IS 'Precio actual de venta al público del producto.';

COMMENT ON COLUMN public.sgc_tbl_producto.stock IS 'Cantidad de unidades disponibles en inventario.';

COMMENT ON COLUMN public.sgc_tbl_producto.estado IS 'Estado lógico del producto (true = activo, false = inactivo).';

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

COMMENT ON TABLE public.sgc_tbl_proveedor IS 'Almacena la información de contacto y datos fiscales de los proveedores.';

COMMENT ON COLUMN public.sgc_tbl_proveedor.id_proveedor IS 'Identificador único (UUID) del proveedor.';

COMMENT ON COLUMN public.sgc_tbl_proveedor.ruc IS 'Número de Registro Único de Contribuyentes (RUC) del proveedor (13 dígitos).';

COMMENT ON COLUMN public.sgc_tbl_proveedor.razon_social IS 'Nombre comercial o razón social del proveedor.';

COMMENT ON COLUMN public.sgc_tbl_proveedor.correo IS 'Dirección de correo electrónico de contacto del proveedor.';

COMMENT ON COLUMN public.sgc_tbl_proveedor.telefono IS 'Número de teléfono o celular de contacto del proveedor (10 dígitos).';

COMMENT ON COLUMN public.sgc_tbl_proveedor.direccion IS 'Dirección física o fiscal del proveedor.';

COMMENT ON COLUMN public.sgc_tbl_proveedor.estado IS 'Estado lógico del proveedor (true = activo, false = inactivo).';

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

COMMENT ON TABLE public.sgc_tbl_venta IS 'Guarda el encabezado o registro general de las ventas realizadas a clientes.';

COMMENT ON COLUMN public.sgc_tbl_venta.id_venta IS 'Identificador único (UUID) de la venta.';

COMMENT ON COLUMN public.sgc_tbl_venta.fecha IS 'Fecha en la que se efectuó la venta.';

COMMENT ON COLUMN public.sgc_tbl_venta.total IS 'Valor total monetario de la venta.';

COMMENT ON COLUMN public.sgc_tbl_venta.id_cliente IS 'Clave foránea que referencia al cliente que realiza la compra (sgc_tbl_cliente).';

COMMENT ON COLUMN public.sgc_tbl_venta.id_empleado IS 'Clave foránea que referencia al empleado que realizó la venta (sgc_tbl_empleado).';

COMMENT ON COLUMN public.sgc_tbl_venta.numero_factura IS 'Número de factura o comprobante emitido al cliente.';

COMMENT ON COLUMN public.sgc_tbl_venta.estado IS 'Estado actual de la venta (ej. pagada, pendiente, anulada).';

-- --- CLAVES PRIMARIAS Y RESTRICCIONES ÚNICAS ---

ALTER TABLE ONLY public.sgc_tbl_auditoria_venta
    ADD CONSTRAINT sgc_tbl_auditoria_venta_pkey PRIMARY KEY (id_auditoria);

ALTER TABLE ONLY public.sgc_tbl_categoria
    ADD CONSTRAINT sgc_tbl_categoria_nombre_key UNIQUE (nombre);

ALTER TABLE ONLY public.sgc_tbl_categoria
    ADD CONSTRAINT sgc_tbl_categoria_pkey PRIMARY KEY (id_categoria);

ALTER TABLE ONLY public.sgc_tbl_cliente
    ADD CONSTRAINT sgc_tbl_cliente_cedula_key UNIQUE (cedula);

ALTER TABLE ONLY public.sgc_tbl_cliente
    ADD CONSTRAINT sgc_tbl_cliente_correo_key UNIQUE (correo);

ALTER TABLE ONLY public.sgc_tbl_cliente
    ADD CONSTRAINT sgc_tbl_cliente_pkey PRIMARY KEY (id_cliente);

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT sgc_tbl_compra_pkey PRIMARY KEY (id_compra);

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT sgc_tbl_detallecompra_pkey PRIMARY KEY (id_det_compra);

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT sgc_tbl_detalleventa_pkey PRIMARY KEY (id_det_venta);

ALTER TABLE ONLY public.sgc_tbl_empleado
    ADD CONSTRAINT sgc_tbl_empleado_cedula_key UNIQUE (cedula);

ALTER TABLE ONLY public.sgc_tbl_empleado
    ADD CONSTRAINT sgc_tbl_empleado_correo_key UNIQUE (correo);

ALTER TABLE ONLY public.sgc_tbl_empleado
    ADD CONSTRAINT sgc_tbl_empleado_pkey PRIMARY KEY (id_empleado);

ALTER TABLE ONLY public.sgc_tbl_pago
    ADD CONSTRAINT sgc_tbl_pago_pkey PRIMARY KEY (id_pago);

ALTER TABLE ONLY public.sgc_tbl_producto
    ADD CONSTRAINT sgc_tbl_producto_codigo_key UNIQUE (codigo);

ALTER TABLE ONLY public.sgc_tbl_producto
    ADD CONSTRAINT sgc_tbl_producto_pkey PRIMARY KEY (id_producto);

ALTER TABLE ONLY public.sgc_tbl_proveedor
    ADD CONSTRAINT sgc_tbl_proveedor_correo_key UNIQUE (correo);

ALTER TABLE ONLY public.sgc_tbl_proveedor
    ADD CONSTRAINT sgc_tbl_proveedor_pkey PRIMARY KEY (id_proveedor);

ALTER TABLE ONLY public.sgc_tbl_proveedor
    ADD CONSTRAINT sgc_tbl_proveedor_ruc_key UNIQUE (ruc);

ALTER TABLE ONLY public.sgc_tbl_venta
    ADD CONSTRAINT sgc_tbl_venta_pkey PRIMARY KEY (id_venta);

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT uq_sgc_tbl_compra_pf UNIQUE (id_proveedor, numero_factura);

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT uq_sgc_tbl_detallecompra_ip UNIQUE (id_compra, id_producto);

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT uq_sgc_tbl_detalleventa_ip UNIQUE (id_venta, id_producto);

-- --- CLAVES FORÁNEAS ---

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT fk_sgc_tbl_compra_sgc_tbl_empleado FOREIGN KEY (id_empleado) REFERENCES public.sgc_tbl_empleado(id_empleado) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_compra
    ADD CONSTRAINT fk_sgc_tbl_compra_sgc_tbl_proveedor FOREIGN KEY (id_proveedor) REFERENCES public.sgc_tbl_proveedor(id_proveedor) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT fk_sgc_tbl_detallecompra_sgc_tbl_compra FOREIGN KEY (id_compra) REFERENCES public.sgc_tbl_compra(id_compra) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_detallecompra
    ADD CONSTRAINT fk_sgc_tbl_detallecompra_sgc_tbl_producto FOREIGN KEY (id_producto) REFERENCES public.sgc_tbl_producto(id_producto) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT fk_sgc_tbl_detalleventa_sgc_tbl_producto FOREIGN KEY (id_producto) REFERENCES public.sgc_tbl_producto(id_producto) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_detalleventa
    ADD CONSTRAINT fk_sgc_tbl_detalleventa_sgc_tbl_venta FOREIGN KEY (id_venta) REFERENCES public.sgc_tbl_venta(id_venta) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_pago
    ADD CONSTRAINT fk_sgc_tbl_pago_sgc_tbl_venta FOREIGN KEY (id_venta) REFERENCES public.sgc_tbl_venta(id_venta) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_producto
    ADD CONSTRAINT fk_sgc_tbl_producto_sgc_tbl_categoria FOREIGN KEY (id_categoria) REFERENCES public.sgc_tbl_categoria(id_categoria) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_venta
    ADD CONSTRAINT fk_sgc_tbl_venta_sgc_tbl_cliente FOREIGN KEY (id_cliente) REFERENCES public.sgc_tbl_cliente(id_cliente) ON DELETE RESTRICT;

ALTER TABLE ONLY public.sgc_tbl_venta
    ADD CONSTRAINT fk_sgc_tbl_venta_sgc_tbl_empleado FOREIGN KEY (id_empleado) REFERENCES public.sgc_tbl_empleado(id_empleado) ON DELETE RESTRICT;

-- --- DATOS INICIALES (REPUESTOS AUTOMOTRICES) ---

INSERT INTO public.sgc_tbl_categoria (id_categoria, nombre, descripcion, estado) VALUES ('0aff4a2e-4093-4d77-8017-15e96c4a4831', 'Motor', 'Repuestos y componentes principales del sistema de motor.', true);
INSERT INTO public.sgc_tbl_categoria (id_categoria, nombre, descripcion, estado) VALUES ('81d87dd7-61e9-4b80-a69e-2f560fcdd6c6', 'Suspensión', 'Amortiguadores, espirales y componentes del sistema de suspensión.', true);
INSERT INTO public.sgc_tbl_categoria (id_categoria, nombre, descripcion, estado) VALUES ('d88e0f45-9d9c-454e-a83d-f00f01bf96a5', 'Filtros', 'Filtros de aceite, aire, combustible y cabina.', true);
INSERT INTO public.sgc_tbl_categoria (id_categoria, nombre, descripcion, estado) VALUES ('1607a5f5-04ee-401d-ab7a-1ff2e6aa5503', 'Frenos', 'Pastillas, discos, zapatas y componentes del sistema de frenado.', true);
INSERT INTO public.sgc_tbl_categoria (id_categoria, nombre, descripcion, estado) VALUES ('4cfd1f31-663a-419b-ba9b-fdc11b3bf801', 'Sistema Eléctrico', 'Alternadores, arrancadores, baterías y componentes eléctricos.', true);
INSERT INTO public.sgc_tbl_cliente (id_cliente, cedula, nombre, correo, telefono, direccion, estado) VALUES ('06da8c33-eac5-4e66-8f2b-64b240746403', '1712345678', 'Juan Carlos Pérez', 'juan.perez@email.com', '0991234567', 'Av. Amazonas N34-12, Quito', true);
INSERT INTO public.sgc_tbl_cliente (id_cliente, cedula, nombre, correo, telefono, direccion, estado) VALUES ('b99cf963-c8ce-4ce5-9391-9dac9cc7d7f3', '0923456789', 'María Fernanda López', 'maria.lopez@email.com', '0987654321', 'Cdla. Kennedy Norte, Guayaquil', true);
INSERT INTO public.sgc_tbl_cliente (id_cliente, cedula, nombre, correo, telefono, direccion, estado) VALUES ('a5fc1e4b-28af-430e-9a4d-e03b7f6ae622', '2101234567', 'Carlos Andrés Zambrano', 'carlos.zambrano@email.com', '0961122334', 'Av. Quito y 20 de Junio, Nueva Loja', true);
INSERT INTO public.sgc_tbl_cliente (id_cliente, cedula, nombre, correo, telefono, direccion, estado) VALUES ('82326228-3526-4529-bfcb-3e978590ae7f', '0102345678', 'Ana Lucía Torres', 'ana.torres@email.com', '0954433221', 'Calle Larga 4-56, Cuenca', true);
INSERT INTO public.sgc_tbl_cliente (id_cliente, cedula, nombre, correo, telefono, direccion, estado) VALUES ('0aa34f74-8495-46f6-aa18-dd76ceb98ac8', '1723456789', 'Luis Fernando Gómez', 'luis.gomez@email.com', '0979988776', 'Av. 6 de Diciembre, Quito', true);
INSERT INTO public.sgc_tbl_empleado (id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato, estado) VALUES ('1e576ef4-70c6-4245-b695-778e14d0b34e', '1709876543', 'Roberto Carlos Silva', 'roberto.silva@empresa.com', 'Gerente General', 1800.00, '2022-01-15', true);
INSERT INTO public.sgc_tbl_empleado (id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato, estado) VALUES ('d90b9c13-2645-4860-9a92-19e551ef52a5', '0918765432', 'Elena Sofía Morales', 'elena.morales@empresa.com', 'Jefa de Compras', 1200.00, '2023-03-10', true);
INSERT INTO public.sgc_tbl_empleado (id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato, estado) VALUES ('8be5ca71-ea44-4dd8-8799-fa48ce79123b', '2109876543', 'Diego Armando Vera', 'diego.vera@empresa.com', 'Vendedor', 650.00, '2024-05-01', true);
INSERT INTO public.sgc_tbl_empleado (id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato, estado) VALUES ('6e6b7909-1a74-4d51-9e65-f25b4b309d94', '1718765432', 'Sofía Alejandra Castro', 'sofia.castro@empresa.com', 'Vendedora', 650.00, '2024-06-15', true);
INSERT INTO public.sgc_tbl_empleado (id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato, estado) VALUES ('70bdc4dd-353f-4564-ba3a-310e1a93811c', '0109876543', 'Miguel Ángel Ríos', 'miguel.rios@empresa.com', 'Cajero', 580.00, '2025-02-01', true);
INSERT INTO public.sgc_tbl_proveedor (id_proveedor, ruc, razon_social, correo, telefono, direccion, estado) VALUES ('b11498ce-bc32-4c55-b4e9-c904c600f157', '1790012345001', 'Importadora AutoPartes S.A.', 'ventas@importadoraautopartes.com', '0224567890', 'Av. de los Shyris, Quito', true);
INSERT INTO public.sgc_tbl_proveedor (id_proveedor, ruc, razon_social, correo, telefono, direccion, estado) VALUES ('a8a76cfa-1cc2-4718-ab09-17f500897a44', '0991122334001', 'Distribuidora Motriz del Pacífico Cía. Ltda.', 'contacto@motrizpacifico.com', '0425678901', 'Av. Juan Tanca Marengo, Guayaquil', true);
INSERT INTO public.sgc_tbl_proveedor (id_proveedor, ruc, razon_social, correo, telefono, direccion, estado) VALUES ('e1556eb4-43ae-438e-b6a5-174bfe3b7194', '1792233445001', 'Filtros y Lubricantes Ecuador S.A.', 'pedidos@filtrosec.com', '0223456789', 'Av. Patria, Quito', true);
INSERT INTO public.sgc_tbl_proveedor (id_proveedor, ruc, razon_social, correo, telefono, direccion, estado) VALUES ('63ee0ec5-69ef-4dff-8b19-1e5bf0fcd40d', '0193344556001', 'Repuestos Andinos S.A.', 'info@repuestosandinos.com', '0728901234', 'Av. Remigio Crespo, Cuenca', true);
INSERT INTO public.sgc_tbl_proveedor (id_proveedor, ruc, razon_social, correo, telefono, direccion, estado) VALUES ('61a9c896-83b6-4dd5-ac63-b1e5daa21bc4', '2194455667001', 'Mayorista Automotriz del Oriente', 'ventas@auto-oriente.com', '0628301234', 'Av. Aguarico, Nueva Loja', true);
INSERT INTO public.sgc_tbl_producto (id_producto, id_categoria, codigo, nombre, descripcion, precio, stock, estado) VALUES ('735ed22b-ddd2-4fb5-84b0-cd599afcec4f', '81d87dd7-61e9-4b80-a69e-2f560fcdd6c6', 'SUS-001', 'Par de Amortiguadores Delanteros', 'Amortiguadores hidráulicos a gas con base reforzada para sedán/SUV', 145.00, 22, true);
INSERT INTO public.sgc_tbl_producto (id_producto, id_categoria, codigo, nombre, descripcion, precio, stock, estado) VALUES ('7878dabd-79b8-4f73-b028-fa6c03517e30', 'd88e0f45-9d9c-454e-a83d-f00f01bf96a5', 'FIL-001', 'Filtro de Aceite Roscado', 'Filtro de aceite estándar con válvula antirretorno', 4.50, 100, true);
INSERT INTO public.sgc_tbl_producto (id_producto, id_categoria, codigo, nombre, descripcion, precio, stock, estado) VALUES ('a667fce0-dae9-40f5-b427-b77fe75468e8', '4cfd1f31-663a-419b-ba9b-fdc11b3bf801', 'ELE-001', 'Alternador 12V 120A', 'Alternador automotriz con regulador integrado y polea de 6 canales', 210.00, 10, true);
INSERT INTO public.sgc_tbl_producto (id_producto, id_categoria, codigo, nombre, descripcion, precio, stock, estado) VALUES ('09caf99b-03dc-45ad-b73d-930351627d88', '0aff4a2e-4093-4d77-8017-15e96c4a4831', 'MOT-001', 'Turbocompresor OEM 2.0L', 'Turbocompresor de geometría fija para motor 2.0L gasolina/diésel', 750.00, 16, true);
INSERT INTO public.sgc_tbl_producto (id_producto, id_categoria, codigo, nombre, descripcion, precio, stock, estado) VALUES ('c6372770-9c64-440f-a1e5-61d62291275b', '1607a5f5-04ee-401d-ab7a-1ff2e6aa5503', 'FRE-001', 'Juego de Pastillas de Freno', 'Pastillas delanteras cerámicas de bajo ruido y alta duración', 65.00, 24, true);
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('73842e47-3e75-4526-b343-7cccf73a60e5', '2026-11-05', 2900.00, 'b11498ce-bc32-4c55-b4e9-c904c600f157', 'd90b9c13-2645-4860-9a92-19e551ef52a5', '001-001-00000101', 'COMPLETADA');
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('deef4a90-cda2-444c-acd9-23d87838478a', '2026-11-12', 1000.00, 'a8a76cfa-1cc2-4718-ab09-17f500897a44', 'd90b9c13-2645-4860-9a92-19e551ef52a5', '001-002-00000202', 'COMPLETADA');
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('9f6bbf45-38ba-4df0-82f7-1b2663eaafdc', '2026-11-20', 160.00, 'e1556eb4-43ae-438e-b6a5-174bfe3b7194', '1e576ef4-70c6-4245-b695-778e14d0b34e', '002-001-00000303', 'COMPLETADA');
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('4cd3f13f-9f6c-4d43-bfb4-c144e5f640ad', '2026-12-02', 450.00, '63ee0ec5-69ef-4dff-8b19-1e5bf0fcd40d', 'd90b9c13-2645-4860-9a92-19e551ef52a5', '001-001-00000404', 'PENDIENTE');
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('2ef8fc10-c6bd-4aac-a1be-bbb03f5bb204', '2026-12-10', 800.00, '61a9c896-83b6-4dd5-ac63-b1e5daa21bc4', '1e576ef4-70c6-4245-b695-778e14d0b34e', '003-001-00000505', 'COMPLETADA');
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('81740f1b-3b02-4124-adb9-60d154dcf9e0', '2026-12-27', 217.00, 'b11498ce-bc32-4c55-b4e9-c904c600f157', '1e576ef4-70c6-4245-b695-778e14d0b34e', '001-001-0090', 'COMPLETADA');
INSERT INTO public.sgc_tbl_compra (id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado) VALUES ('54fe0a85-264c-406f-bb20-c8eb69ea46bd', '2026-12-27', 1940.00, 'b11498ce-bc32-4c55-b4e9-c904c600f157', 'd90b9c13-2645-4860-9a92-19e551ef52a5', '001-001-00000999', 'COMPLETADA');
INSERT INTO public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) VALUES ('bfd23588-37d3-4b29-82b5-97843ddb024d', '2026-12-01', 750.00, '06da8c33-eac5-4e66-8f2b-64b240746403', '8be5ca71-ea44-4dd8-8799-fa48ce79123b', '001-001-00000001', 'COMPLETADA');
INSERT INTO public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) VALUES ('f721d0e8-472b-4607-aa43-66059cf5e1b9', '2026-12-05', 290.00, 'b99cf963-c8ce-4ce5-9391-9dac9cc7d7f3', '6e6b7909-1a74-4d51-9e65-f25b4b309d94', '001-001-00000002', 'COMPLETADA');
INSERT INTO public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) VALUES ('2041654f-6b67-44e6-a297-368e22a154f4', '2026-12-11', 45.00, 'a5fc1e4b-28af-430e-9a4d-e03b7f6ae622', '8be5ca71-ea44-4dd8-8799-fa48ce79123b', '001-001-00000003', 'COMPLETADA');
INSERT INTO public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) VALUES ('53fdcc3f-f48a-45e8-88d8-4ea629962cee', '2026-12-15', 130.00, '82326228-3526-4529-bfcb-3e978590ae7f', '6e6b7909-1a74-4d51-9e65-f25b4b309d94', '001-001-00000004', 'COMPLETADA');
INSERT INTO public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) VALUES ('d6fc56d2-c92f-4bba-b743-4ca47d8c5dce', '2026-12-20', 210.00, '0aa34f74-8495-46f6-aa18-dd76ceb98ac8', '70bdc4dd-353f-4564-ba3a-310e1a93811c', '001-001-00000005', 'COMPLETADA');
INSERT INTO public.sgc_tbl_venta (id_venta, fecha, total, id_cliente, id_empleado, numero_factura, estado) VALUES ('827ff067-0b77-4575-9388-4a309296b951', '2026-12-27', 1565.00, '06da8c33-eac5-4e66-8f2b-64b240746403', '8be5ca71-ea44-4dd8-8799-fa48ce79123b', '001-001-00000100', 'COMPLETADA');
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('31834876-4b3b-4925-b3a4-53c02fa7f91c', '73842e47-3e75-4526-b343-7cccf73a60e5', '09caf99b-03dc-45ad-b73d-930351627d88', 5, 580.00);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('6c8b0820-8116-4003-bc03-73a506bab5c1', 'deef4a90-cda2-444c-acd9-23d87838478a', '735ed22b-ddd2-4fb5-84b0-cd599afcec4f', 10, 100.00);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('5d6539c7-3760-4c0b-a007-da55571017d5', '9f6bbf45-38ba-4df0-82f7-1b2663eaafdc', '7878dabd-79b8-4f73-b028-fa6c03517e30', 50, 3.20);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('b1307cf1-4f89-4b1a-88ce-5a1ba33c9664', '4cd3f13f-9f6c-4d43-bfb4-c144e5f640ad', 'c6372770-9c64-440f-a1e5-61d62291275b', 10, 45.00);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('38dbe0d3-782e-4131-9055-5c697724add9', '2ef8fc10-c6bd-4aac-a1be-bbb03f5bb204', 'a667fce0-dae9-40f5-b427-b77fe75468e8', 5, 160.00);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('1749f2b0-efed-4b9e-9399-3cbe161017f8', '81740f1b-3b02-4124-adb9-60d154dcf9e0', '09caf99b-03dc-45ad-b73d-930351627d88', 10, 5.45);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('58104f7f-b216-465a-9caf-1dc7143637ec', '81740f1b-3b02-4124-adb9-60d154dcf9e0', '735ed22b-ddd2-4fb5-84b0-cd599afcec4f', 5, 8.50);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('15c459b2-9918-4b65-b0dd-4e32207ff3dd', '81740f1b-3b02-4124-adb9-60d154dcf9e0', '7878dabd-79b8-4f73-b028-fa6c03517e30', 12, 10.00);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('380088ab-5170-4678-a05c-23547581409f', '54fe0a85-264c-406f-bb20-c8eb69ea46bd', '09caf99b-03dc-45ad-b73d-930351627d88', 3, 580.00);
INSERT INTO public.sgc_tbl_detallecompra (id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES ('13ba98ca-d15b-4771-87eb-616b7c59d6e0', '54fe0a85-264c-406f-bb20-c8eb69ea46bd', '735ed22b-ddd2-4fb5-84b0-cd599afcec4f', 2, 100.00);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('901e7992-663d-4374-b3ed-44204ae1b94a', 'bfd23588-37d3-4b29-82b5-97843ddb024d', '09caf99b-03dc-45ad-b73d-930351627d88', 1, 750.00);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('c0bdd0f0-6648-4b8c-adee-cd2bc7fb6639', 'f721d0e8-472b-4607-aa43-66059cf5e1b9', '735ed22b-ddd2-4fb5-84b0-cd599afcec4f', 2, 145.00);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('6b279d85-e948-4767-97b7-1bee982be950', '2041654f-6b67-44e6-a297-368e22a154f4', '7878dabd-79b8-4f73-b028-fa6c03517e30', 10, 4.50);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('32dabed9-8ca2-4ad9-b111-d4227449e992', '53fdcc3f-f48a-45e8-88d8-4ea629962cee', 'c6372770-9c64-440f-a1e5-61d62291275b', 2, 65.00);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('48eb9ad4-1d96-4f02-8ae5-e008563fbfeb', 'd6fc56d2-c92f-4bba-b743-4ca47d8c5dce', 'a667fce0-dae9-40f5-b427-b77fe75468e8', 1, 210.00);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('0475c639-b6b5-43de-a7c5-401b8bae3279', '827ff067-0b77-4575-9388-4a309296b951', '09caf99b-03dc-45ad-b73d-930351627d88', 2, 750.00);
INSERT INTO public.sgc_tbl_detalleventa (id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES ('1d20a341-ea1e-437e-b6b9-8cc99604bea0', '827ff067-0b77-4575-9388-4a309296b951', 'c6372770-9c64-440f-a1e5-61d62291275b', 1, 65.00);
INSERT INTO public.sgc_tbl_pago (id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) VALUES ('9b3c1716-16d4-4921-98b0-670b0206d29e', 'bfd23588-37d3-4b29-82b5-97843ddb024d', '2026-12-01', 750.00, 'TRANSFERENCIA', 'TRANSF-BP-8849201', 'CONFIRMADO');
INSERT INTO public.sgc_tbl_pago (id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) VALUES ('10743939-29e2-48aa-9bc7-d61c73c910bb', 'f721d0e8-472b-4607-aa43-66059cf5e1b9', '2026-12-05', 290.00, 'TARJETA', 'VOUCHER-VISA-4410', 'CONFIRMADO');
INSERT INTO public.sgc_tbl_pago (id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) VALUES ('81f3e205-bf84-42a2-bbf5-767974e4c891', '2041654f-6b67-44e6-a297-368e22a154f4', '2026-12-11', 45.00, 'EFECTIVO', 'CAJA-PRINCIPAL-003', 'CONFIRMADO');
INSERT INTO public.sgc_tbl_pago (id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) VALUES ('dff9140a-4168-4608-87cd-dfa40854222a', '53fdcc3f-f48a-45e8-88d8-4ea629962cee', '2026-12-15', 130.00, 'TRANSFERENCIA', 'TRANSF-BG-9930112', 'CONFIRMADO');
INSERT INTO public.sgc_tbl_pago (id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) VALUES ('a4dfd6ac-ab2c-4069-9006-be5e12560ef2', 'd6fc56d2-c92f-4bba-b743-4ca47d8c5dce', '2026-12-20', 210.00, 'TARJETA', 'VOUCHER-MC-7721', 'CONFIRMADO');
INSERT INTO public.sgc_tbl_auditoria_venta (id_auditoria, id_venta, operacion, fecha_hora, usuario_bd, datos_anteriores, datos_nuevos) VALUES ('54636f07-221b-4312-8750-8161c0445946', '827ff067-0b77-4575-9388-4a309296b951', 'INSERT', '2026-12-27 23:05:48.541547', 'postgres', NULL, '{"fecha": "2026-12-27", "total": 0.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}');
INSERT INTO public.sgc_tbl_auditoria_venta (id_auditoria, id_venta, operacion, fecha_hora, usuario_bd, datos_anteriores, datos_nuevos) VALUES ('7f629a0c-776f-4713-b49c-97b597f83d3b', '827ff067-0b77-4575-9388-4a309296b951', 'UPDATE', '2026-12-27 23:05:48.541547', 'postgres', '{"fecha": "2026-12-27", "total": 0.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}', '{"fecha": "2026-12-27", "total": 1500.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}');
INSERT INTO public.sgc_tbl_auditoria_venta (id_auditoria, id_venta, operacion, fecha_hora, usuario_bd, datos_anteriores, datos_nuevos) VALUES ('a76bba88-d89b-43df-91c9-4ac9987a90e9', '827ff067-0b77-4575-9388-4a309296b951', 'UPDATE', '2026-12-27 23:05:48.541547', 'postgres', '{"fecha": "2026-12-27", "total": 1500.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}', '{"fecha": "2026-12-27", "total": 1565.00, "estado": "COMPLETADA", "id_venta": "827ff067-0b77-4575-9388-4a309296b951", "id_cliente": "06da8c33-eac5-4e66-8f2b-64b240746403", "id_empleado": "8be5ca71-ea44-4dd8-8799-fa48ce79123b", "numero_factura": "001-001-00000100"}');
