/*
  Pruebas de obras sociales, planes y aranceles (migración 15)
  ------------------------------------------------------------
  Que paciente, plan, práctica y lista sean de la misma obra social (claves
  compuestas: error 547), las vigencias y códigos repetidos (2627), los importes
  y los permisos de rol_aplicacion.

  Cada prueba es un lote que corre dentro de una transacción que se deshace
  (ROLLBACK). Los datos de base (dos obras sociales ficticias con un plan y una
  práctica cada una) se crean al principio y se borran al final.
  Requisito: que exista el usuario 1.
*/
USE SistemaOdontologico;
SET NOCOUNT ON;

DECLARE @R TABLE (
    Nro INT IDENTITY(1,1),
    Prueba NVARCHAR(200),
    Esperado NVARCHAR(100),
    Obtenido NVARCHAR(400),
    Resultado VARCHAR(5)
);

EXEC sp_set_session_context 'IdUsuario', 1;

-- Por si quedaron de una corrida cortada.
DELETE a FROM Arancel a JOIN ObraSocial o ON o.IdObraSocial = a.IdObraSocial WHERE o.Nombre LIKE N'OS Prueba %';
DELETE l FROM ListaArancel l JOIN ObraSocial o ON o.IdObraSocial = l.IdObraSocial WHERE o.Nombre LIKE N'OS Prueba %';
DELETE FROM Paciente WHERE DNI = 'PRUEBA-OBRAS';
DELETE p FROM Prestacion p JOIN ObraSocial o ON o.IdObraSocial = p.IdObraSocial WHERE o.Nombre LIKE N'OS Prueba %';
DELETE p FROM PlanObraSocial p JOIN ObraSocial o ON o.IdObraSocial = p.IdObraSocial WHERE o.Nombre LIKE N'OS Prueba %';
DELETE FROM ObraSocial WHERE Nombre LIKE N'OS Prueba %';
IF USER_ID('app_prueba_obras') IS NOT NULL DROP USER app_prueba_obras;

INSERT INTO ObraSocial (Nombre) VALUES (N'OS Prueba A'), (N'OS Prueba B');
INSERT INTO PlanObraSocial (IdObraSocial, Nombre)
SELECT IdObraSocial, N'Plan ' + RIGHT(Nombre, 1) FROM ObraSocial WHERE Nombre LIKE N'OS Prueba %';
INSERT INTO Prestacion (IdObraSocial, Codigo, Descripcion)
SELECT IdObraSocial, '06.03.01', N'Cuota 1 - Ortodoncia Fija' FROM ObraSocial WHERE Nombre LIKE N'OS Prueba %';
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-OBRAS');

CREATE USER app_prueba_obras WITHOUT LOGIN;
ALTER ROLE rol_aplicacion ADD MEMBER app_prueba_obras;

-- Atajos que usan los lotes: @A/@B obra social, @PlanA/@PlanB, @PrA/@PrB práctica, @Pac paciente.
DECLARE @Atajos NVARCHAR(MAX) = N'
DECLARE @A INT = (SELECT IdObraSocial FROM ObraSocial WHERE Nombre = N''OS Prueba A'');
DECLARE @B INT = (SELECT IdObraSocial FROM ObraSocial WHERE Nombre = N''OS Prueba B'');
DECLARE @PlanA INT = (SELECT IdPlan FROM PlanObraSocial WHERE IdObraSocial = @A);
DECLARE @PlanB INT = (SELECT IdPlan FROM PlanObraSocial WHERE IdObraSocial = @B);
DECLARE @PrA INT = (SELECT IdPrestacion FROM Prestacion WHERE IdObraSocial = @A);
DECLARE @PrB INT = (SELECT IdPrestacion FROM Prestacion WHERE IdObraSocial = @B);
DECLARE @Pac INT = (SELECT IdPaciente FROM Paciente WHERE DNI = ''PRUEBA-OBRAS'');
DECLARE @Lista INT;
';

DECLARE @Casos TABLE (Nro INT IDENTITY(1,1), Prueba NVARCHAR(200), Esperado NVARCHAR(100), Lote NVARCHAR(MAX));
INSERT INTO @Casos (Prueba, Esperado, Lote) VALUES
(N'Paciente con obra social y un plan de ella', N'Permitido',
 N'UPDATE Paciente SET IdObraSocial = @A, IdPlan = @PlanA WHERE IdPaciente = @Pac;'),
(N'Paciente con obra social y sin plan', N'Permitido',
 N'UPDATE Paciente SET IdObraSocial = @A, IdPlan = NULL WHERE IdPaciente = @Pac;'),
(N'Paciente con un plan de otra obra social', N'Error 547',
 N'UPDATE Paciente SET IdObraSocial = @A, IdPlan = @PlanB WHERE IdPaciente = @Pac;'),
(N'Paciente con plan y sin obra social', N'Error 547',
 N'UPDATE Paciente SET IdObraSocial = NULL, IdPlan = @PlanA WHERE IdPaciente = @Pac;'),
(N'Obra social con nombre repetido', N'Error 2627',
 N'INSERT INTO ObraSocial (Nombre) VALUES (N''OS Prueba A'');'),
(N'Plan con edad mínima mayor que la máxima', N'Error 547',
 N'INSERT INTO PlanObraSocial (IdObraSocial, Nombre, EdadMinima, EdadMaxima) VALUES (@A, N''Raro'', 19, 8);'),
(N'Mismo código de práctica dos veces en una obra social', N'Error 2627',
 N'INSERT INTO Prestacion (IdObraSocial, Codigo, Descripcion) VALUES (@A, ''06.03.01'', N''Repetida'');'),
(N'Lista sin indicar quién la carga: queda la usuaria de la sesión', N'Permitido',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   IF NOT EXISTS (SELECT 1 FROM ListaArancel WHERE IdObraSocial = @A AND IdUsuario = 1)
       THROW 50999, ''No se completó la usuaria.'', 1;'),
(N'Dos listas de una obra social con la misma vigencia', N'Error 2627',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01''), (@A, N''Lista 2'', ''2026-11-01'');'),
(N'Arancel de una práctica y un plan de la obra social de la lista', N'Permitido',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   SET @Lista = SCOPE_IDENTITY();
   INSERT INTO Arancel (IdLista, IdPrestacion, IdPlan, IdObraSocial, Importe) VALUES (@Lista, @PrA, @PlanA, @A, 42085.86);'),
(N'Arancel con una práctica de otra obra social', N'Error 547',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   SET @Lista = SCOPE_IDENTITY();
   INSERT INTO Arancel (IdLista, IdPrestacion, IdPlan, IdObraSocial, Importe) VALUES (@Lista, @PrB, @PlanA, @A, 100);'),
(N'Arancel con un plan de otra obra social', N'Error 547',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   SET @Lista = SCOPE_IDENTITY();
   INSERT INTO Arancel (IdLista, IdPrestacion, IdPlan, IdObraSocial, Importe) VALUES (@Lista, @PrA, @PlanB, @A, 100);'),
(N'Arancel declarado de otra obra social que su lista', N'Error 547',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   SET @Lista = SCOPE_IDENTITY();
   INSERT INTO Arancel (IdLista, IdPrestacion, IdPlan, IdObraSocial, Importe) VALUES (@Lista, @PrB, @PlanB, @B, 100);'),
(N'Arancel con importe negativo', N'Error 547',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   SET @Lista = SCOPE_IDENTITY();
   INSERT INTO Arancel (IdLista, IdPrestacion, IdPlan, IdObraSocial, Importe) VALUES (@Lista, @PrA, @PlanA, @A, -1);'),
(N'La aplicación borra una lista cargada por error y se van sus valores', N'Permitido',
 N'INSERT INTO ListaArancel (IdObraSocial, Nombre, VigenteDesde) VALUES (@A, N''Lista 1'', ''2026-11-01'');
   SET @Lista = SCOPE_IDENTITY();
   INSERT INTO Arancel (IdLista, IdPrestacion, IdPlan, IdObraSocial, Importe) VALUES (@Lista, @PrA, @PlanA, @A, 100);
   EXECUTE AS USER = N''app_prueba_obras'';
   DELETE FROM ListaArancel WHERE IdLista = @Lista;
   REVERT;
   IF EXISTS (SELECT 1 FROM Arancel WHERE IdLista = @Lista) THROW 50999, ''Quedaron valores de la lista borrada.'', 1;'),
(N'La aplicación borra una obra social', N'Error 229',
 N'EXECUTE AS USER = N''app_prueba_obras'';
   DELETE FROM ObraSocial WHERE IdObraSocial = @B;'),
(N'La aplicación borra una práctica', N'Error 229',
 N'EXECUTE AS USER = N''app_prueba_obras'';
   DELETE FROM Prestacion WHERE IdPrestacion = @PrB;'),
(N'La aplicación desactiva un plan', N'Permitido',
 N'EXECUTE AS USER = N''app_prueba_obras'';
   UPDATE PlanObraSocial SET Activo = 0 WHERE IdPlan = @PlanB;
   REVERT;');

DECLARE @Nro INT = 1, @Prueba NVARCHAR(200), @Esperado NVARCHAR(100), @Lote NVARCHAR(MAX);
WHILE @Nro <= (SELECT MAX(Nro) FROM @Casos)
BEGIN
    SELECT @Prueba = Prueba, @Esperado = Esperado, @Lote = @Atajos + Lote FROM @Casos WHERE Nro = @Nro;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC sp_executesql @Lote;
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF USER_NAME() = N'app_prueba_obras' REVERT;
        INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                          IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
    END CATCH;
    SET @Nro += 1;
END;

------------------------------------------------------------------
EXEC sp_set_session_context 'IdUsuario', NULL;

DROP USER app_prueba_obras;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-OBRAS';
DELETE p FROM Prestacion p JOIN ObraSocial o ON o.IdObraSocial = p.IdObraSocial WHERE o.Nombre LIKE N'OS Prueba %';
DELETE p FROM PlanObraSocial p JOIN ObraSocial o ON o.IdObraSocial = p.IdObraSocial WHERE o.Nombre LIKE N'OS Prueba %';
DELETE FROM ObraSocial WHERE Nombre LIKE N'OS Prueba %';

SELECT Nro, Resultado, Prueba, Esperado, Obtenido FROM @R ORDER BY Nro;
