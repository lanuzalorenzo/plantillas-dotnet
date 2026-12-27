using System.Net;
using System.Text;
using CompanyWeb.Services;

namespace CompanyWeb.Tests;

public sealed class ApiClientTests
{
    [Fact]
    public async Task Lee_el_mensaje_de_la_api()
    {
        using var manejador = new ManejadorFalso(HttpStatusCode.OK, """{"mensaje":"Hola"}""");
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cliente = new ApiClient(http);

        var mensaje = await cliente.ObtenerSaludoAsync();

        Assert.Equal("Hola", mensaje);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("""{"mensaje":null}""")]
    public async Task Una_respuesta_sin_mensaje_devuelve_null(string cuerpo)
    {
        using var manejador = new ManejadorFalso(HttpStatusCode.OK, cuerpo);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cliente = new ApiClient(http);

        Assert.Null(await cliente.ObtenerSaludoAsync());
    }

    [Theory]
    [InlineData("""{"mensaje":""}""")]
    [InlineData("""{"mensaje":"   "}""")]
    public async Task Un_mensaje_vacio_llega_al_cliente_para_clasificarlo(string cuerpo)
    {
        using var manejador = new ManejadorFalso(HttpStatusCode.OK, cuerpo);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cliente = new ApiClient(http);

        var mensaje = await cliente.ObtenerSaludoAsync();

        Assert.NotNull(mensaje);
        Assert.True(string.IsNullOrWhiteSpace(mensaje));
    }

    [Fact]
    public async Task Un_error_de_la_api_se_propaga()
    {
        using var manejador = new ManejadorFalso(HttpStatusCode.InternalServerError, "{}");
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cliente = new ApiClient(http);

        await Assert.ThrowsAsync<HttpRequestException>(() => cliente.ObtenerSaludoAsync());
    }

    [Theory]
    [InlineData("no-es-json")]
    [InlineData("[]")]
    [InlineData("""{"mensaje":42}""")]
    public async Task Un_contrato_invalido_lanza_JsonException(string cuerpo)
    {
        using var manejador = new ManejadorFalso(HttpStatusCode.OK, cuerpo);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cliente = new ApiClient(http);

        await Assert.ThrowsAnyAsync<System.Text.Json.JsonException>(() => cliente.ObtenerSaludoAsync());
    }

    internal sealed class ManejadorFalso(HttpStatusCode estado, string cuerpo) : HttpMessageHandler
    {
        public int Llamadas { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken)
        {
            Llamadas++;
            return Task.FromResult(new HttpResponseMessage(estado)
            {
                Content = new StringContent(cuerpo, Encoding.UTF8, "application/json")
            });
        }
    }
}
