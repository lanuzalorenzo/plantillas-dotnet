using System.Text.Json;

namespace CompanyWeb.Services;

/// <summary>Cliente HTTP mínimo para la API que consume la aplicación.</summary>
public sealed class ApiClient(HttpClient http)
{
    public async Task<string?> ObtenerSaludoAsync(CancellationToken cancellationToken = default)
    {
        using var respuesta = await http.GetAsync("api/saludo", cancellationToken);
        respuesta.EnsureSuccessStatusCode();

        await using var contenido = await respuesta.Content.ReadAsStreamAsync(cancellationToken);
        using var documento = await JsonDocument.ParseAsync(contenido, cancellationToken: cancellationToken);
        var raiz = documento.RootElement;
        if (raiz.ValueKind != JsonValueKind.Object)
        {
            throw new JsonException("La respuesta de la API no es un objeto JSON.");
        }

        if (!raiz.TryGetProperty("mensaje", out var mensaje) || mensaje.ValueKind == JsonValueKind.Null)
        {
            return null;
        }

        if (mensaje.ValueKind != JsonValueKind.String)
        {
            throw new JsonException("El campo «mensaje» de la API no es una cadena.");
        }

        return mensaje.GetString();
    }
}
