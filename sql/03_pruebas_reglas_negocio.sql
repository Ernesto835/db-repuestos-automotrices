-- Estado inicial
SELECT id_producto, codigo, nombre, precio, stock
FROM public.sgc_tbl_producto
ORDER BY codigo;

SELECT
    id_compra,
    numero_factura,
    estado,
    total AS total_en_tabla,
    public.fn_sgc_calcular_total_compra(id_compra) AS total_calculado_fn
FROM public.sgc_tbl_compra
ORDER BY fecha, numero_factura;

-- Función fn_sgc_calcular_total_compra
SELECT
    c.numero_factura,
    c.total AS total_guardado,
    public.fn_sgc_calcular_total_compra(c.id_compra) AS total_calculado
FROM public.sgc_tbl_compra c
WHERE c.numero_factura = '001-001-00000101';

-- Prueba de error: compra inexistente
SELECT public.fn_sgc_calcular_total_compra('00000000-0000-0000-0000-000000000000');

-- Compra válida (JSONB, COMMIT y triggers de stock y total)
CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157',
    'd90b9c13-2645-4860-9a92-19e551ef52a5',
    '001-001-00001001',
    '[
        {"id_producto": "09caf99b-03dc-45ad-b73d-930351627d88", "cantidad": 2, "costo_unitario": 580.00},
        {"id_producto": "c6372770-9c64-440f-a1e5-61d62291275b", "cantidad": 4, "costo_unitario": 45.00}
    ]'::JSONB
);

SELECT
    id_compra,
    numero_factura,
    estado,
    total AS total_actualizado_trigger,
    public.fn_sgc_calcular_total_compra(id_compra) AS total_verificado_fn
FROM public.sgc_tbl_compra
WHERE numero_factura = '001-001-00001001';

SELECT p.codigo, p.nombre, dc.cantidad, dc.costo_unitario, dc.subtotal
FROM public.sgc_tbl_detallecompra dc
JOIN public.sgc_tbl_compra c ON c.id_compra = dc.id_compra
JOIN public.sgc_tbl_producto p ON p.id_producto = dc.id_producto
WHERE c.numero_factura = '001-001-00001001'
ORDER BY p.codigo;

SELECT codigo, nombre, stock
FROM public.sgc_tbl_producto
WHERE codigo IN ('MOT-001', 'FRE-001')
ORDER BY codigo;

-- Compra inválida (segundo producto inexistente -> ROLLBACK)
SELECT codigo, nombre, stock AS stock_antes
FROM public.sgc_tbl_producto
WHERE codigo = 'FIL-001';

CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157',
    'd90b9c13-2645-4860-9a92-19e551ef52a5',
    '001-001-00001002',
    '[
        {"id_producto": "7878dabd-79b8-4f73-b028-fa6c03517e30", "cantidad": 5, "costo_unitario": 3.20},
        {"id_producto": "00000000-0000-0000-0000-000000000000", "cantidad": 2, "costo_unitario": 25.00}
    ]'::JSONB
);

SELECT * FROM public.sgc_tbl_compra WHERE numero_factura = '001-001-00001002';

SELECT codigo, nombre, stock AS stock_despues_rollback
FROM public.sgc_tbl_producto
WHERE codigo = 'FIL-001';

-- Validaciones adicionales: cantidad 0 y factura duplicada
CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157',
    'd90b9c13-2645-4860-9a92-19e551ef52a5',
    '001-001-00001003',
    '[
        {"id_producto": "7878dabd-79b8-4f73-b028-fa6c03517e30", "cantidad": 0, "costo_unitario": 3.20}
    ]'::JSONB
);

CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157',
    'd90b9c13-2645-4860-9a92-19e551ef52a5',
    '001-001-00001001',
    '[
        {"id_producto": "7878dabd-79b8-4f73-b028-fa6c03517e30", "cantidad": 1, "costo_unitario": 3.20}
    ]'::JSONB
);
