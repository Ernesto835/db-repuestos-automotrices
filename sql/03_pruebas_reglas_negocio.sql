-- ============================================================================
-- PRUEBAS DE REGLAS DE NEGOCIO - COMERCIALIZACIÓN DE REPUESTOS AUTOMOTRICES
-- Base de datos: db_repuestos_automotrices (PostgreSQL 17)
-- Ejecutar bloque por bloque en pgAdmin 4 (Query Tool) para capturas.
-- IMPORTANTE: Ejecutar cada CALL de forma individual (no dentro de BEGIN..END).
-- ============================================================================

-- ============================================================================
-- 0. ESTADO INICIAL DE REFERENCIA (ANTES DE LAS PRUEBAS)
-- ============================================================================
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


-- ============================================================================
-- 1. FUNCIÓN ALMACENADA: fn_sgc_calcular_total_compra(uuid)
-- ============================================================================

-- 1.1 [VÁLIDO] Calcular el total de la compra 001-001-00000101 (esperado: 2900.00)
SELECT
    c.numero_factura,
    c.total AS total_guardado,
    public.fn_sgc_calcular_total_compra(c.id_compra) AS total_calculado
FROM public.sgc_tbl_compra c
WHERE c.numero_factura = '001-001-00000101';

-- 1.2 [ERROR ESPERADO] UUID de compra inexistente
SELECT public.fn_sgc_calcular_total_compra('00000000-0000-0000-0000-000000000000');


-- ============================================================================
-- 2. OPERACIÓN VÁLIDA: proc_sgc_registrar_compra (JSONB + COMMIT + Triggers)
--    Compra a Importadora AutoPartes S.A. con 2 repuestos:
--      - MOT-001 (Turbocompresor OEM 2.0L): 2 x 580.00 = 1160.00
--      - FRE-001 (Juego de Pastillas de Freno): 4 x 45.00 = 180.00
--    Total esperado (Trigger 2): 1340.00
--    Stock esperado (Trigger 1): MOT-001 (+2), FRE-001 (+4)
-- ============================================================================
CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157', -- Proveedor: Importadora AutoPartes S.A.
    'd90b9c13-2645-4860-9a92-19e551ef52a5', -- Empleado: Elena Sofía Morales
    '001-001-00001001',
    '[
        {"id_producto": "09caf99b-03dc-45ad-b73d-930351627d88", "cantidad": 2, "costo_unitario": 580.00},
        {"id_producto": "c6372770-9c64-440f-a1e5-61d62291275b", "cantidad": 4, "costo_unitario": 45.00}
    ]'::JSONB
);

-- Verificar cabecera y total automático (esperado: 1340.00, estado COMPLETADA)
SELECT
    id_compra,
    numero_factura,
    estado,
    total AS total_actualizado_trigger,
    public.fn_sgc_calcular_total_compra(id_compra) AS total_verificado_fn
FROM public.sgc_tbl_compra
WHERE numero_factura = '001-001-00001001';

-- Verificar detalles registrados
SELECT p.codigo, p.nombre, dc.cantidad, dc.costo_unitario, dc.subtotal
FROM public.sgc_tbl_detallecompra dc
JOIN public.sgc_tbl_compra c ON c.id_compra = dc.id_compra
JOIN public.sgc_tbl_producto p ON p.id_producto = dc.id_producto
WHERE c.numero_factura = '001-001-00001001'
ORDER BY p.codigo;

-- Verificar incremento de stock (Trigger 1)
SELECT codigo, nombre, stock
FROM public.sgc_tbl_producto
WHERE codigo IN ('MOT-001', 'FRE-001')
ORDER BY codigo;


-- ============================================================================
-- 3. OPERACIÓN INVÁLIDA: DEMOSTRACIÓN DE REVERSIÓN (ROLLBACK)
--    El primer ítem (FIL-001) es VÁLIDO, pero el segundo ítem tiene un
--    id_producto inexistente. El procedimiento debe revertir TODA la compra:
--      - NO debe quedar cabecera con factura '001-001-00001002'.
--      - NO debe quedar detalle de FIL-001.
--      - NO debe incrementarse el stock de FIL-001.
-- ============================================================================

-- 3.1 Stock de FIL-001 antes del intento fallido
SELECT codigo, nombre, stock AS stock_antes
FROM public.sgc_tbl_producto
WHERE codigo = 'FIL-001';

-- 3.2 [ERROR ESPERADO - ROLLBACK] Segundo producto inexistente
CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157', -- Proveedor: Importadora AutoPartes S.A.
    'd90b9c13-2645-4860-9a92-19e551ef52a5', -- Empleado: Elena Sofía Morales
    '001-001-00001002',
    '[
        {"id_producto": "7878dabd-79b8-4f73-b028-fa6c03517e30", "cantidad": 5, "costo_unitario": 3.20},
        {"id_producto": "00000000-0000-0000-0000-000000000000", "cantidad": 2, "costo_unitario": 25.00}
    ]'::JSONB
);

-- 3.3 Confirmar que la compra NO existe (0 filas) y que el stock NO cambió
SELECT * FROM public.sgc_tbl_compra WHERE numero_factura = '001-001-00001002';

SELECT codigo, nombre, stock AS stock_despues_rollback
FROM public.sgc_tbl_producto
WHERE codigo = 'FIL-001';

-- 3.4 [ERROR ESPERADO - ROLLBACK] Cantidad inválida (0 o negativa)
CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157',
    'd90b9c13-2645-4860-9a92-19e551ef52a5',
    '001-001-00001003',
    '[
        {"id_producto": "7878dabd-79b8-4f73-b028-fa6c03517e30", "cantidad": 0, "costo_unitario": 3.20}
    ]'::JSONB
);

-- 3.5 [ERROR ESPERADO - ROLLBACK] Factura duplicada
CALL public.proc_sgc_registrar_compra(
    'b11498ce-bc32-4c55-b4e9-c904c600f157',
    'd90b9c13-2645-4860-9a92-19e551ef52a5',
    '001-001-00001001',
    '[
        {"id_producto": "7878dabd-79b8-4f73-b028-fa6c03517e30", "cantidad": 1, "costo_unitario": 3.20}
    ]'::JSONB
);


-- ============================================================================
-- 4. LIMPIEZA OPCIONAL (para dejar la BD en estado base tras las pruebas)
--    Descomente si desea revertir la compra de prueba 001-001-00001001.
--    Al eliminar el detalle, el Trigger 1 descuenta el stock automáticamente.
-- ============================================================================
-- DELETE FROM public.sgc_tbl_detallecompra
-- WHERE id_compra = (SELECT id_compra FROM public.sgc_tbl_compra WHERE numero_factura = '001-001-00001001');
-- DELETE FROM public.sgc_tbl_compra
-- WHERE numero_factura = '001-001-00001001';
