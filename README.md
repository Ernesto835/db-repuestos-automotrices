# Base de Datos de Repuestos Automotrices — PostgreSQL 17

Repositorio técnico de la evaluación sobre diseño e implementación de bases de datos relacionales, automatización de reglas de negocio e ingeniería inversa sobre **`db_repuestos_automotrices`** (esquema `public`, PostgreSQL 17).

## Estructura del repositorio

```text
db-repuestos-automotrices/
├── sql/
│   ├── 01_creacion_tablas_y_datos.sql        # Creación de extensión, tablas, PK, FK, UNIQUE, CHECK, comentarios e INSERTs
│   ├── 02_funciones_procedimientos_triggers.sql # Funciones, procedimientos almacenados y triggers
│   └── 03_pruebas_reglas_negocio.sql         # Pruebas verificadas (operación válida e inválida con ROLLBACK)
├── diagramas/
│   ├── INSTRUCCIONES_ERD.md                  # Pasos para exportar los diagramas desde DBeaver y pgAdmin
│   ├── erd_dbeaver.png                       # Diagrama ERD exportado desde DBeaver
│   └── erd_pgadmin.png                       # Diagrama ERD exportado desde pgAdmin 4
├── .gitignore
└── README.md
```

## Modelo de datos (Parte 1)

Se implementan las 10 entidades solicitadas en `public`, más una tabla adicional de auditoría:

| N.º | Entidad | Tabla PostgreSQL | Restricciones clave |
|---:|---|---|---|
| 1 | Cliente | `sgc_tbl_cliente` | `PK(id_cliente)`, `UNIQUE(cedula, correo)`, `CHECK(cedula ~ '^[0-9]{10}$')` |
| 2 | Empleado | `sgc_tbl_empleado` | `PK(id_empleado)`, `UNIQUE(cedula, correo)`, `CHECK(cedula 10 dígitos, salario > 0)` |
| 3 | Proveedor | `sgc_tbl_proveedor` | `PK(id_proveedor)`, `UNIQUE(ruc, correo)`, `CHECK(ruc ~ '^[0-9]{13}$')` |
| 4 | Categoría | `sgc_tbl_categoria` | `PK(id_categoria)`, `UNIQUE(nombre)` |
| 5 | Producto | `sgc_tbl_producto` | `PK(id_producto)`, `FK(id_categoria)`, `UNIQUE(codigo)`, `CHECK(precio > 0, stock >= 0)` |
| 6 | Compra | `sgc_tbl_compra` | `PK(id_compra)`, `FK(id_proveedor, id_empleado)`, `UNIQUE(id_proveedor, numero_factura)`, `CHECK(total >= 0, estado IN ('PENDIENTE','COMPLETADA','ANULADA'))` |
| 7 | Detalle de compra | `sgc_tbl_detallecompra` | `PK(id_det_compra)`, `FK(id_compra, id_producto)`, `UNIQUE(id_compra, id_producto)`, `CHECK(cantidad > 0, costo_unitario > 0)` |
| 8 | Venta | `sgc_tbl_venta` | `PK(id_venta)`, `FK(id_cliente, id_empleado)`, `CHECK(total >= 0, estado IN ('PENDIENTE','COMPLETADA','ANULADA'))` |
| 9 | Detalle de venta | `sgc_tbl_detalleventa` | `PK(id_det_venta)`, `FK(id_venta, id_producto)`, `UNIQUE(id_venta, id_producto)`, `CHECK(cantidad > 0, precio_unitario > 0)` |
| 10 | Pago | `sgc_tbl_pago` | `PK(id_pago)`, `FK(id_venta)`, `CHECK(monto > 0, estado IN ('PENDIENTE','CONFIRMADO','ANULADO'))` |
| Extra | Auditoría de ventas | `sgc_tbl_auditoria_venta` | `PK(id_auditoria)`, `CHECK(operacion IN ('INSERT','UPDATE','DELETE'))` |

### Catálogo de ejemplo (repuestos automotrices)

- **Motor:** `MOT-001` — Turbocompresor OEM 2.0L (`$750.00`, stock `16`)
- **Suspensión:** `SUS-001` — Par de Amortiguadores Delanteros (`$145.00`, stock `22`)
- **Filtros:** `FIL-001` — Filtro de Aceite Roscado (`$4.50`, stock `100`)
- **Frenos:** `FRE-001` — Juego de Pastillas de Freno (`$65.00`, stock `24`)
- **Sistema Eléctrico:** `ELE-001` — Alternador 12V 120A (`$210.00`, stock `10`)

## Reglas de negocio implementadas (Parte 2)

1. **Función almacenada — `public.fn_sgc_calcular_total_compra(input_id_compra uuid)`**
   - Valida que el identificador no sea nulo y que la compra exista.
   - Calcula `COALESCE(SUM(subtotal), 0.00)` sobre `sgc_tbl_detallecompra`.
2. **Procedimiento almacenado — `public.proc_sgc_registrar_compra(uuid, uuid, varchar, jsonb)`**
   - Valida proveedor activo, empleado activo, número de factura obligatorio y no duplicado, y estructura del array JSONB (`id_producto`, `cantidad`, `costo_unitario`).
   - Inserta la cabecera en `sgc_tbl_compra` con estado `'COMPLETADA'` y cada ítem en `sgc_tbl_detallecompra`.
   - Controla transacciones con `EXCEPTION WHEN OTHERS`, ejecutando `ROLLBACK` ante cualquier fallo o `COMMIT` si toda la operación es válida.
3. **Trigger 1 — `trg_sgc_detallecompra_stock` (`BEFORE INSERT/UPDATE/DELETE` en `sgc_tbl_detallecompra`)**
   - Invoca `fn_trg_sgc_detallecompra_stock()`.
   - Cuando la compra asociada tiene estado `'COMPLETADA'`, incrementa el stock al insertar detalles, ajusta la diferencia neta al actualizar y descuenta al eliminar (validando que el stock no quede negativo).
   - Complementado por `trg_sgc_compra_cambio_estado_stock` (`AFTER UPDATE` en `sgc_tbl_compra`) para reflejar transiciones de estado.
4. **Trigger 2 — `trg_sgc_detallecompra_total` (`AFTER INSERT/UPDATE/DELETE` en `sgc_tbl_detallecompra`)**
   - Invoca `fn_trg_sgc_detallecompra_total()`, que recalcula y actualiza `sgc_tbl_compra.total` utilizando `fn_sgc_calcular_total_compra`.

## Objetos complementarios existentes

Además de los objetos obligatorios de compras, `db_repuestos_automotrices` incluye funciones, procedimientos y triggers para el flujo comercial completo:
- Ventas: `fn_sgc_calcular_total_venta`, `proc_sgc_registrar_venta`, `trg_sgc_detalleventa_stock`, `trg_sgc_detalleventa_total`, `trg_sgc_venta_cambio_estado_stock`.
- Inventario y pagos: `fn_sgc_consultar_stock_producto`, `fn_sgc_calcular_saldo_pendiente`, `proc_sgc_registrar_pago`, `trg_sgc_pago_validar_saldo`.
- Auditoría: `trg_sgc_venta_auditoria` sobre `sgc_tbl_auditoria_venta`.

## Pruebas realizadas (`sql/03_pruebas_reglas_negocio.sql`)

Resultados verificados sobre `db_repuestos_automotrices`:

- **Función `fn_sgc_calcular_total_compra`:**
  - Compra `001-001-00000101`: retornó `2900.00` (coincide con el total guardado).
  - UUID inexistente: lanzó error controlado (`La compra con id 00000000-0000-0000-0000-000000000000 no existe.`).
- **Operación válida (`001-001-00001001`):**
  - Se registraron `MOT-001` (2 × `$580.00` = `$1160.00`) y `FRE-001` (4 × `$45.00` = `$180.00`).
  - Total actualizado automáticamente a **`1340.00`**.
  - Stock incrementado automáticamente: `MOT-001` (`16 -> 18`), `FRE-001` (`24 -> 28`).
- **Operación inválida / `ROLLBACK` (`001-001-00001002`):**
  - Primer ítem válido (`FIL-001`, cantidad 5) y segundo ítem con UUID inexistente.
  - Lanzó error (`El producto 00000000-0000-0000-0000-000000000000 no existe o está en estado inactivo.`).
  - Se verificó `0` filas en `sgc_tbl_compra` para `001-001-00001002` y el stock de `FIL-001` permaneció sin cambios (`100`).
- **Validaciones adicionales:** cantidad `0` (`001-001-00001003`) y factura duplicada (`001-001-00001001`) rechazadas correctamente.

## Ejecución de los scripts SQL

Ejecutar en orden sobre una base de datos PostgreSQL 17 llamada `db_repuestos_automotrices`:

```bash
psql -U postgres -d db_repuestos_automotrices -f sql/01_creacion_tablas_y_datos.sql
psql -U postgres -d db_repuestos_automotrices -f sql/02_funciones_procedimientos_triggers.sql
# Opcional (pruebas bloque por bloque en pgAdmin o psql):
psql -U postgres -d db_repuestos_automotrices -f sql/03_pruebas_reglas_negocio.sql
```

*(Nota: la base de datos `db_repuestos_automotrices` debe existir previamente. Nunca incluir credenciales en el repositorio.)*

## Diagramas ERD (Parte 3)

Consulte [diagramas/INSTRUCCIONES_ERD.md](diagramas/INSTRUCCIONES_ERD.md) para exportar `erd_dbeaver.png` y `erd_pgadmin.png` directamente desde **DBeaver** y **pgAdmin 4**.
