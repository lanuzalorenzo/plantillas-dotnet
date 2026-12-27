using System.Text.Json;

namespace CompanyWeb.Services;

public enum EstadoSaludo
{
    Cargando,
    Exito,
    Vacio,
    Error
}

public sealed class SaludoCargador(ApiClient api)
{
    private bool _enCurso;

    public EstadoSaludo Estado { get; private set; } = EstadoSaludo.Cargando;

    public string? Mensaje { get; private set; }

    public async Task CargarAsync(CancellationToken cancellationToken = default)
    {
        if (_enCurso)
        {
            return;
        }

        _enCurso = true;
        Estado = EstadoSaludo.Cargando;
        Mensaje = null;
        try
        {
            var mensaje = await api.ObtenerSaludoAsync(cancellationToken);
            var recortado = mensaje?.Trim();
            if (string.IsNullOrEmpty(recortado))
            {
                Estado = EstadoSaludo.Vacio;
                return;
            }

            Mensaje = recortado;
            Estado = EstadoSaludo.Exito;
        }
        catch (Exception excepcion) when (excepcion is HttpRequestException or JsonException or TaskCanceledException or NotSupportedException)
        {
            Estado = EstadoSaludo.Error;
        }
        finally
        {
            _enCurso = false;
        }
    }
}
