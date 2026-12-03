using System.Buffers.Binary;
using System.Security.Cryptography;
using System.Text;

namespace SistemaOdonto.Aplicacion.Autenticacion;

/// <summary>
/// Códigos de un solo uso basados en el tiempo (RFC 6238, HMAC-SHA1, 6 dígitos, 30 segundos),
/// compatibles con Google Authenticator, Microsoft Authenticator y similares.
/// </summary>
public static class Totp
{
    public const int Digitos = 6;
    public const int SegundosPorPaso = 30;
    /// <summary>Se acepta el código del intervalo anterior y del siguiente, por diferencias de reloj.</summary>
    public const int ToleranciaPasos = 1;

    public static byte[] GenerarSecreto() => RandomNumberGenerator.GetBytes(20);

    public static long Paso(DateTimeOffset momento) => momento.ToUnixTimeSeconds() / SegundosPorPaso;

    public static string Codigo(byte[] secreto, long paso, int digitos = Digitos)
    {
        Span<byte> contador = stackalloc byte[8];
        BinaryPrimitives.WriteInt64BigEndian(contador, paso);
        Span<byte> hash = stackalloc byte[20];
        HMACSHA1.HashData(secreto, contador, hash);

        var desplazamiento = hash[^1] & 0x0F;
        var binario = BinaryPrimitives.ReadInt32BigEndian(hash.Slice(desplazamiento, 4)) & 0x7FFFFFFF;
        return (binario % (int)Math.Pow(10, digitos)).ToString().PadLeft(digitos, '0');
    }

    /// <summary>Devuelve el paso al que corresponde el código, o null si no coincide con ninguno cercano.</summary>
    public static long? Verificar(byte[] secreto, string codigo, DateTimeOffset ahora)
    {
        codigo = codigo.Replace(" ", "");
        if (codigo.Length != Digitos || !codigo.All(char.IsAsciiDigit)) return null;

        var actual = Paso(ahora);
        for (var p = actual - ToleranciaPasos; p <= actual + ToleranciaPasos; p++)
        {
            if (CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(Codigo(secreto, p)), Encoding.ASCII.GetBytes(codigo)))
                return p;
        }
        return null;
    }

    /// <summary>Dirección otpauth:// que la app de autenticación lee desde el código QR.</summary>
    public static string UriConfiguracion(string emisor, string cuenta, byte[] secreto) =>
        $"otpauth://totp/{Uri.EscapeDataString(emisor)}:{Uri.EscapeDataString(cuenta)}" +
        $"?secret={Base32(secreto)}&issuer={Uri.EscapeDataString(emisor)}&digits={Digitos}&period={SegundosPorPaso}";

    public static string Base32(byte[] datos)
    {
        const string alfabeto = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
        var resultado = new StringBuilder((datos.Length * 8 + 4) / 5);
        int buffer = 0, bits = 0;
        foreach (var b in datos)
        {
            buffer = (buffer << 8) | b;
            bits += 8;
            while (bits >= 5)
            {
                resultado.Append(alfabeto[(buffer >> (bits - 5)) & 31]);
                bits -= 5;
            }
        }
        if (bits > 0) resultado.Append(alfabeto[(buffer << (5 - bits)) & 31]);
        return resultado.ToString();
    }
}
