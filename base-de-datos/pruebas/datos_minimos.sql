-- Datos ficticios mínimos para correr las suites sobre una base recién creada
-- (las suites usan la usuaria 1 como odontóloga y la consulta 1; los demás datos los crean ellas).
-- Solo para bases de prueba vacías: nunca sobre la base real.
SET NOCOUNT ON;
IF NOT EXISTS (SELECT 1 FROM Usuario)
BEGIN
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Usuario Prueba', 'prueba@ejemplo.com', 'HASH_FICTICIO_NO_USAR', 'Odontologa');
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Ficticio', '00000000');
    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdUsuarioRegistro, FechaHoraConsulta) VALUES (1, 1, 1, '2026-10-10 10:00');
END
