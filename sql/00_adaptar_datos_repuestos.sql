-- ============================================================================
-- Adaptación de datos de ejemplo al dominio: Repuestos Automotrices
-- Base de datos: db_repuestos_automotrices (conserva UUIDs, FK, precios y stock)
-- ============================================================================

BEGIN;

-- 1. Categorías
UPDATE public.sgc_tbl_categoria
SET nombre = 'Motor',
    descripcion = 'Repuestos y componentes principales del sistema de motor.'
WHERE id_categoria = '0aff4a2e-4093-4d77-8017-15e96c4a4831';

UPDATE public.sgc_tbl_categoria
SET nombre = 'Suspensión',
    descripcion = 'Amortiguadores, espirales y componentes del sistema de suspensión.'
WHERE id_categoria = '81d87dd7-61e9-4b80-a69e-2f560fcdd6c6';

UPDATE public.sgc_tbl_categoria
SET nombre = 'Filtros',
    descripcion = 'Filtros de aceite, aire, combustible y cabina.'
WHERE id_categoria = 'd88e0f45-9d9c-454e-a83d-f00f01bf96a5';

UPDATE public.sgc_tbl_categoria
SET nombre = 'Frenos',
    descripcion = 'Pastillas, discos, zapatas y componentes del sistema de frenado.'
WHERE id_categoria = '1607a5f5-04ee-401d-ab7a-1ff2e6aa5503';

UPDATE public.sgc_tbl_categoria
SET nombre = 'Sistema Eléctrico',
    descripcion = 'Alternadores, arrancadores, baterías y componentes eléctricos.'
WHERE id_categoria = '4cfd1f31-663a-419b-ba9b-fdc11b3bf801';

-- 2. Productos (repuestos automotrices; mantiene precios, stock y relaciones)
UPDATE public.sgc_tbl_producto
SET codigo = 'MOT-001',
    nombre = 'Turbocompresor OEM 2.0L',
    descripcion = 'Turbocompresor de geometría fija para motor 2.0L gasolina/diésel'
WHERE id_producto = '09caf99b-03dc-45ad-b73d-930351627d88';

UPDATE public.sgc_tbl_producto
SET codigo = 'SUS-001',
    nombre = 'Par de Amortiguadores Delanteros',
    descripcion = 'Amortiguadores hidráulicos a gas con base reforzada para sedán/SUV'
WHERE id_producto = '735ed22b-ddd2-4fb5-84b0-cd599afcec4f';

UPDATE public.sgc_tbl_producto
SET codigo = 'FIL-001',
    nombre = 'Filtro de Aceite Roscado',
    descripcion = 'Filtro de aceite estándar con válvula antirretorno'
WHERE id_producto = '7878dabd-79b8-4f73-b028-fa6c03517e30';

UPDATE public.sgc_tbl_producto
SET codigo = 'FRE-001',
    nombre = 'Juego de Pastillas de Freno',
    descripcion = 'Pastillas delanteras cerámicas de bajo ruido y alta duración'
WHERE id_producto = 'c6372770-9c64-440f-a1e5-61d62291275b';

UPDATE public.sgc_tbl_producto
SET codigo = 'ELE-001',
    nombre = 'Alternador 12V 120A',
    descripcion = 'Alternador automotriz con regulador integrado y polea de 6 canales'
WHERE id_producto = 'a667fce0-dae9-40f5-b427-b77fe75468e8';

-- 3. Proveedores
UPDATE public.sgc_tbl_proveedor
SET razon_social = 'Importadora AutoPartes S.A.',
    correo = 'ventas@importadoraautopartes.com'
WHERE id_proveedor = 'b11498ce-bc32-4c55-b4e9-c904c600f157';

UPDATE public.sgc_tbl_proveedor
SET razon_social = 'Distribuidora Motriz del Pacífico Cía. Ltda.',
    correo = 'contacto@motrizpacifico.com'
WHERE id_proveedor = 'a8a76cfa-1cc2-4718-ab09-17f500897a44';

UPDATE public.sgc_tbl_proveedor
SET razon_social = 'Filtros y Lubricantes Ecuador S.A.',
    correo = 'pedidos@filtrosec.com'
WHERE id_proveedor = 'e1556eb4-43ae-438e-b6a5-174bfe3b7194';

UPDATE public.sgc_tbl_proveedor
SET razon_social = 'Repuestos Andinos S.A.',
    correo = 'info@repuestosandinos.com'
WHERE id_proveedor = '63ee0ec5-69ef-4dff-8b19-1e5bf0fcd40d';

UPDATE public.sgc_tbl_proveedor
SET razon_social = 'Mayorista Automotriz del Oriente',
    correo = 'ventas@auto-oriente.com'
WHERE id_proveedor = '61a9c896-83b6-4dd5-ac63-b1e5daa21bc4';

COMMIT;
