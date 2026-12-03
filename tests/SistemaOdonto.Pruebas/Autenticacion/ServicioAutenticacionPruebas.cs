using Microsoft.Extensions.Time.Testing;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Pruebas.Autenticacion;

public class ServicioAutenticacionPruebas
{
    private const string Email = "ana@ejemplo.com";
    private const string Clave = "una-clave-larga-1";

    private readonly FakeTimeProvider _reloj = new(new DateTimeOffset(2030, 1, 7, 12, 0, 0, TimeSpan.Zero));
    private readonly RepositorioEnMemoria _repo = new();
    private readonly ProtectorFalso _protector = new();
    private readonly ServicioAutenticacion _servicio;
    private readonly Usuario _ana;

    public ServicioAutenticacionPruebas()
    {
        var hasheador = new HasheadorFalso();
        _servicio = new ServicioAutenticacion(_repo, hasheador, _protector, _reloj);
        _ana = Usuario.Crear("Ana", Email, Roles.Odontologa, hasheador.Hashear(Clave));
        _repo.Agregar(_ana);
    }

    private async Task<byte[]> ConfigurarAppAsync()
    {
        var config = await _servicio.ObtenerConfiguracionTotpAsync(_ana.IdUsuario, default);
        var secreto = _protector.Desproteger(_ana.SecretoTotp!);
        var r = await _servicio.VerificarCodigoAsync(_ana.IdUsuario, CodigoActual(secreto), default);
        Assert.Equal(EstadoCodigo.Correcto, r.Estado);
        Assert.NotNull(config);
        _reloj.Advance(TimeSpan.FromSeconds(30));
        return secreto;
    }

    private string CodigoActual(byte[] secreto) => Totp.Codigo(secreto, Totp.Paso(_reloj.GetUtcNow()));

    [Fact]
    public async Task Contrasena_correcta_sin_app_pide_configurarla()
    {
        var r = await _servicio.VerificarContrasenaAsync(" ANA@ejemplo.com ", Clave, default);
        Assert.Equal(EstadoIngreso.RequiereConfigurarTotp, r.Estado);
    }

    [Fact]
    public async Task Contrasena_correcta_con_app_pide_codigo()
    {
        await ConfigurarAppAsync();
        var r = await _servicio.VerificarContrasenaAsync(Email, Clave, default);
        Assert.Equal(EstadoIngreso.RequiereCodigo, r.Estado);
    }

    [Fact]
    public async Task Email_inexistente_y_contrasena_incorrecta_dan_la_misma_respuesta()
    {
        var inexistente = await _servicio.VerificarContrasenaAsync("nadie@ejemplo.com", Clave, default);
        var incorrecta = await _servicio.VerificarContrasenaAsync(Email, "otra-clave-larga", default);
        Assert.Equal(EstadoIngreso.CredencialesInvalidas, inexistente.Estado);
        Assert.Equal(EstadoIngreso.CredencialesInvalidas, incorrecta.Estado);
        Assert.Null(incorrecta.Usuario);
    }

    [Fact]
    public async Task Cinco_errores_bloquean_la_cuenta_aun_con_la_contrasena_correcta()
    {
        for (var i = 0; i < 4; i++)
            Assert.Equal(EstadoIngreso.CredencialesInvalidas, (await _servicio.VerificarContrasenaAsync(Email, "mal", default)).Estado);

        Assert.Equal(EstadoIngreso.Bloqueado, (await _servicio.VerificarContrasenaAsync(Email, "mal", default)).Estado);
        Assert.Equal(EstadoIngreso.Bloqueado, (await _servicio.VerificarContrasenaAsync(Email, Clave, default)).Estado);
    }

    [Fact]
    public async Task El_bloqueo_se_levanta_a_los_15_minutos()
    {
        for (var i = 0; i < 5; i++) await _servicio.VerificarContrasenaAsync(Email, "mal", default);

        _reloj.Advance(TimeSpan.FromMinutes(14));
        Assert.Equal(EstadoIngreso.Bloqueado, (await _servicio.VerificarContrasenaAsync(Email, Clave, default)).Estado);
        _reloj.Advance(TimeSpan.FromMinutes(1));
        Assert.Equal(EstadoIngreso.RequiereConfigurarTotp, (await _servicio.VerificarContrasenaAsync(Email, Clave, default)).Estado);
    }

    [Fact]
    public async Task Los_codigos_incorrectos_suman_al_bloqueo_y_la_contrasena_sola_no_lo_reinicia()
    {
        await ConfigurarAppAsync();
        for (var i = 0; i < 4; i++)
        {
            await _servicio.VerificarContrasenaAsync(Email, Clave, default);
            Assert.Equal(EstadoCodigo.Incorrecto, (await _servicio.VerificarCodigoAsync(_ana.IdUsuario, "000000", default)).Estado);
        }

        await _servicio.VerificarContrasenaAsync(Email, Clave, default);
        Assert.Equal(EstadoCodigo.Bloqueado, (await _servicio.VerificarCodigoAsync(_ana.IdUsuario, "000000", default)).Estado);
    }

    [Fact]
    public async Task Un_ingreso_completo_reinicia_los_errores()
    {
        var secreto = await ConfigurarAppAsync();
        for (var i = 0; i < 4; i++) await _servicio.VerificarContrasenaAsync(Email, "mal", default);

        await _servicio.VerificarContrasenaAsync(Email, Clave, default);
        Assert.Equal(EstadoCodigo.Correcto, (await _servicio.VerificarCodigoAsync(_ana.IdUsuario, CodigoActual(secreto), default)).Estado);
        Assert.Equal(0, _ana.IntentosFallidos);
    }

    [Fact]
    public async Task El_mismo_codigo_no_sirve_dos_veces()
    {
        var secreto = await ConfigurarAppAsync();
        var codigo = CodigoActual(secreto);

        Assert.Equal(EstadoCodigo.Correcto, (await _servicio.VerificarCodigoAsync(_ana.IdUsuario, codigo, default)).Estado);
        Assert.Equal(EstadoCodigo.Incorrecto, (await _servicio.VerificarCodigoAsync(_ana.IdUsuario, codigo, default)).Estado);
    }

    [Fact]
    public async Task Recargar_la_configuracion_no_cambia_la_clave_hasta_confirmarla()
    {
        var primera = await _servicio.ObtenerConfiguracionTotpAsync(_ana.IdUsuario, default);
        var segunda = await _servicio.ObtenerConfiguracionTotpAsync(_ana.IdUsuario, default);
        Assert.Equal(primera!.SecretoBase32, segunda!.SecretoBase32);

        await ConfigurarAppAsync();
        Assert.Null(await _servicio.ObtenerConfiguracionTotpAsync(_ana.IdUsuario, default));
    }

    [Fact]
    public async Task La_clave_se_guarda_cifrada()
    {
        var config = await _servicio.ObtenerConfiguracionTotpAsync(_ana.IdUsuario, default);
        Assert.DoesNotContain(config!.SecretoBase32, _ana.SecretoTotp!);
        Assert.StartsWith(ProtectorFalso.Prefijo, _ana.SecretoTotp);
    }

    [Fact]
    public async Task Confirmar_la_app_o_cambiar_la_contrasena_invalida_las_sesiones()
    {
        var sello = _ana.SelloSeguridad;
        Assert.True(await _servicio.SesionVigenteAsync(_ana.IdUsuario, sello, default));

        await ConfigurarAppAsync();
        Assert.False(await _servicio.SesionVigenteAsync(_ana.IdUsuario, sello, default));

        sello = _ana.SelloSeguridad;
        _ana.CambiarContrasena("h:otra");
        Assert.False(await _servicio.SesionVigenteAsync(_ana.IdUsuario, sello, default));
    }

    [Fact]
    public async Task Contrasena_con_hash_viejo_se_rehashea()
    {
        _ana.ActualizarHash("viejo:" + Clave);
        var r = await _servicio.VerificarContrasenaAsync(Email, Clave, default);
        Assert.Equal(EstadoIngreso.RequiereConfigurarTotp, r.Estado);
        Assert.Equal("h:" + Clave, _ana.ContrasenaHash);
    }

    [Theory]
    [InlineData("corta", false)]
    [InlineData("doce-letras!", true)]
    public void Largo_minimo_de_contrasena(string contrasena, bool valida)
    {
        Assert.Equal(valida, ServicioAutenticacion.ValidarContrasenaNueva(contrasena) is null);
    }

    private sealed class RepositorioEnMemoria : IRepositorioUsuarios
    {
        private readonly List<Usuario> _usuarios = [];

        public Task<Usuario?> BuscarPorEmailAsync(string email, CancellationToken ct) =>
            Task.FromResult(_usuarios.SingleOrDefault(u => u.Email == email));

        public Task<Usuario?> BuscarPorIdAsync(int idUsuario, CancellationToken ct) =>
            Task.FromResult(_usuarios.SingleOrDefault(u => u.IdUsuario == idUsuario));

        public void Agregar(Usuario usuario) => _usuarios.Add(usuario);

        public Task GuardarAsync(CancellationToken ct) => Task.CompletedTask;
    }

    private sealed class HasheadorFalso : IHasheadorContrasenas
    {
        public string Hashear(string contrasena) => "h:" + contrasena;

        public VerificacionContrasena Verificar(string hash, string contrasena) =>
            hash == "h:" + contrasena ? VerificacionContrasena.Correcta
            : hash == "viejo:" + contrasena ? VerificacionContrasena.CorrectaRehashear
            : VerificacionContrasena.Incorrecta;
    }

    private sealed class ProtectorFalso : IProtectorSecretos
    {
        public const string Prefijo = "cifrado:";

        public string Proteger(byte[] secreto) => Prefijo + Convert.ToHexString(secreto);

        public byte[] Desproteger(string secretoProtegido) => Convert.FromHexString(secretoProtegido[Prefijo.Length..]);
    }
}
