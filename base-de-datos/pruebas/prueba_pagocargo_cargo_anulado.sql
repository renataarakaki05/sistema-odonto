
USE SistemaOdontologico;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    -- Anulamos temporalmente el cargo ficticio.
    UPDATE Cargo
    SET Estado = 'Anulado', MotivoAnulacion = N'Prueba'
    WHERE IdCargo = 1;

    -- Creamos un pago ficticio para la prueba.
    INSERT INTO Pago (
        IdPaciente,
        IdUsuario,
        Importe,
        MetodoPago,
        Observaciones
    )
    VALUES (
        1,
        1,
        100.00,
        'Efectivo',
        'Pago ficticio para probar el trigger'
    );

    DECLARE @IdPagoPrueba INT = SCOPE_IDENTITY();

    -- Intentamos aplicar el pago al cargo anulado.
    INSERT INTO PagoCargo (
        IdPago,
        IdCargo,
        ImporteAplicado
    )
    VALUES (
        @IdPagoPrueba,
        1,
        1.00
    );

    -- Si llega hasta acá, la validación no funcionó.
    ROLLBACK TRANSACTION;

    SELECT
        'ERROR: se permitió aplicar el pago a un cargo anulado.'
        AS Resultado;

END TRY
BEGIN CATCH

    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;

    IF ERROR_NUMBER() = 50009
    BEGIN
        SELECT
            'CORRECTO: se rechazó el pago a un cargo anulado.'
            AS Resultado,
            ERROR_MESSAGE() AS Detalle;
    END
    ELSE
    BEGIN
        SELECT
            ERROR_NUMBER() AS NumeroError,
            ERROR_MESSAGE() AS Detalle;
    END;

END CATCH;
GO
