using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Agenda;

namespace SistemaOdonto.Pruebas.Agenda;

public class TurnoPruebas
{
    private static readonly DateTime Inicio = new(2030, 1, 8, 9, 0, 0);

    private static Turno Nuevo(int duracion = 30) => Turno.Crear(1, 2, Inicio, duracion, false, null);

    [Fact]
    public void Calcula_el_fin_con_la_duracion_y_descarta_los_segundos()
    {
        var turno = Turno.Crear(1, 2, Inicio.AddSeconds(42), 60, false, "  Cementado  ");
        Assert.Equal(Inicio, turno.FechaHoraInicio);
        Assert.Equal(Inicio.AddHours(1), turno.FechaHoraFin);
        Assert.Equal("Cementado", turno.Observaciones);
        Assert.Equal(EstadosTurno.Reservado, turno.EstadoTurno);
        Assert.Equal(EstadosAsistencia.Pendiente, turno.EstadoAsistencia);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(5)]
    [InlineData(300)]
    public void Rechaza_duraciones_fuera_de_rango(int minutos)
    {
        var error = Assert.Throws<ErrorDeValidacion>(() => Nuevo(minutos));
        Assert.Contains("duracionMinutos", error.Errores.Keys);
    }

    [Fact]
    public void Cancelar_exige_motivo_y_no_se_repite()
    {
        var turno = Nuevo();
        Assert.Contains("motivo", Assert.Throws<ErrorDeValidacion>(() => turno.Cancelar("  ")).Errores.Keys);

        turno.Cancelar(" Viaje ");
        Assert.Equal(EstadosTurno.Cancelado, turno.EstadoTurno);
        Assert.Equal("Viaje", turno.MotivoCancelacion);
        Assert.Throws<ErrorDeValidacion>(() => turno.Cancelar("otra"));
        Assert.Throws<ErrorDeValidacion>(() => turno.Reprogramar(Inicio.AddDays(1), 30));
    }

    [Fact]
    public void Llegada_registra_hora_y_usuaria_y_se_puede_corregir()
    {
        var turno = Nuevo();
        turno.RegistrarAsistencia(EstadosAsistencia.Presente, 7, Inicio.AddMinutes(-5));
        Assert.Equal(Inicio.AddMinutes(-5), turno.HoraLlegada);
        Assert.Equal(7, turno.IdUsuarioRegistroLlegada);

        // Corregir a "tarde" mantiene la hora en que llegó.
        turno.RegistrarAsistencia(EstadosAsistencia.Tardanza, 8, Inicio.AddMinutes(30));
        Assert.Equal(Inicio.AddMinutes(-5), turno.HoraLlegada);
        Assert.Equal(7, turno.IdUsuarioRegistroLlegada);

        turno.RegistrarAsistencia(EstadosAsistencia.Pendiente, 7, Inicio.AddMinutes(31));
        Assert.Null(turno.HoraLlegada);
        Assert.Null(turno.IdUsuarioRegistroLlegada);
    }

    [Fact]
    public void Llegada_solo_el_dia_del_turno_y_falta_despues_de_la_hora()
    {
        var turno = Nuevo();
        Assert.Throws<ErrorDeValidacion>(() => turno.RegistrarAsistencia(EstadosAsistencia.Presente, 7, Inicio.AddDays(-1)));
        Assert.Throws<ErrorDeValidacion>(() => turno.RegistrarAsistencia(EstadosAsistencia.Ausente, 7, Inicio.AddMinutes(-1)));
        Assert.Throws<ErrorDeValidacion>(() => turno.RegistrarAsistencia("Llegó", 7, Inicio));

        turno.RegistrarAsistencia(EstadosAsistencia.Ausente, 7, Inicio.AddMinutes(20));
        Assert.Equal(EstadosAsistencia.Ausente, turno.EstadoAsistencia);
        Assert.Null(turno.HoraLlegada);
        // Con la asistencia registrada ya no se mueve ni se cancela.
        Assert.Throws<ErrorDeValidacion>(() => turno.Reprogramar(Inicio.AddDays(1), 30));
        Assert.Throws<ErrorDeValidacion>(() => turno.Cancelar("x"));
    }

    [Fact]
    public void Confirmar_atencion_requiere_llegada_y_despues_congela_la_asistencia()
    {
        var turno = Nuevo();
        Assert.Throws<ErrorDeValidacion>(() => turno.ConfirmarAtencion(2, Inicio));

        turno.RegistrarAsistencia(EstadosAsistencia.Presente, 7, Inicio);
        turno.ConfirmarAtencion(2, Inicio.AddMinutes(40));
        Assert.True(turno.ConsultaRealizada);
        Assert.Equal(2, turno.IdUsuarioConfirmaConsulta);

        Assert.Throws<ErrorDeValidacion>(() => turno.ConfirmarAtencion(2, Inicio.AddMinutes(41)));
        Assert.Throws<ErrorDeValidacion>(() => turno.RegistrarAsistencia(EstadosAsistencia.Ausente, 7, Inicio.AddMinutes(41)));
    }

    [Fact]
    public void Reprogramar_cambia_inicio_y_fin()
    {
        var turno = Nuevo();
        turno.Reprogramar(Inicio.AddDays(2).AddHours(1), 60);
        Assert.Equal(Inicio.AddDays(2).AddHours(1), turno.FechaHoraInicio);
        Assert.Equal(Inicio.AddDays(2).AddHours(2), turno.FechaHoraFin);
    }

    [Fact]
    public void Disponibilidad_valida_horas_y_estado()
    {
        var d = Disponibilidad.Crear(2, 1, Inicio.Date.AddHours(6), Inicio.Date.AddHours(14), EstadosDisponibilidad.Disponible);
        Assert.True(d.SeSuperponeCon(Inicio.Date.AddHours(13), Inicio.Date.AddHours(15)));
        Assert.False(d.SeSuperponeCon(Inicio.Date.AddHours(14), Inicio.Date.AddHours(15)));

        var error = Assert.Throws<ErrorDeValidacion>(() =>
            Disponibilidad.Crear(2, 1, Inicio.Date.AddHours(14), Inicio.Date.AddHours(6), "Libre"));
        Assert.Equal(["estado", "hasta"], error.Errores.Keys.Order());
    }
}
