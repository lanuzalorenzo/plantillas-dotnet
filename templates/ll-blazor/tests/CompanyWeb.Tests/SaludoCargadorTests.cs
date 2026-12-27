using System.Net;
using CompanyWeb.Services;

namespace CompanyWeb.Tests;

public sealed class SaludoCargadorTests
{
    [Fact]
    public async Task Un_mensaje_con_texto_pasa_a_exito()
    {
        using var manejador = new ApiClientTests.ManejadorFalso(HttpStatusCode.OK, """{"mensaje":"  Hola  "}""");
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cargador = new SaludoCargador(new ApiClient(http));

        await cargador.CargarAsync();

        Assert.Equal(EstadoSaludo.Exito, cargador.Estado);
        Assert.Equal("Hola", cargador.Mensaje);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("""{"mensaje":null}""")]
    [InlineData("""{"mensaje":""}""")]
    [InlineData("""{"mensaje":"   "}""")]
    public async Task Sin_texto_util_pasa_a_vacio(string cuerpo)
    {
        using var manejador = new ApiClientTests.ManejadorFalso(HttpStatusCode.OK, cuerpo);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cargador = new SaludoCargador(new ApiClient(http));

        await cargador.CargarAsync();

        Assert.Equal(EstadoSaludo.Vacio, cargador.Estado);
        Assert.Null(cargador.Mensaje);
    }

    [Theory]
    [InlineData(HttpStatusCode.InternalServerError, "{}")]
    [InlineData(HttpStatusCode.OK, "no-es-json")]
    [InlineData(HttpStatusCode.OK, "[]")]
    [InlineData(HttpStatusCode.OK, """{"mensaje":false}""")]
    public async Task Un_fallo_o_contrato_roto_pasa_a_error(HttpStatusCode estado, string cuerpo)
    {
        using var manejador = new ApiClientTests.ManejadorFalso(estado, cuerpo);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cargador = new SaludoCargador(new ApiClient(http));

        await cargador.CargarAsync();

        Assert.Equal(EstadoSaludo.Error, cargador.Estado);
        Assert.Null(cargador.Mensaje);
    }

    [Fact]
    public async Task El_reintento_pasa_por_carga_y_emite_una_segunda_peticion()
    {
        var liberar = new TaskCompletionSource();
        using var manejador = new ManejadorReintento(liberar.Task);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cargador = new SaludoCargador(new ApiClient(http));

        await cargador.CargarAsync();
        Assert.Equal(EstadoSaludo.Error, cargador.Estado);

        var reintento = cargador.CargarAsync();
        Assert.Equal(EstadoSaludo.Cargando, cargador.Estado);
        liberar.SetResult();
        await reintento;

        Assert.Equal(2, manejador.Llamadas);
        Assert.Equal(EstadoSaludo.Exito, cargador.Estado);
        Assert.Equal("Hola", cargador.Mensaje);
    }

    [Fact]
    public async Task Una_llamada_mientras_carga_no_duplica_la_peticion()
    {
        var liberar = new TaskCompletionSource();
        using var manejador = new ManejadorRetenido(liberar.Task);
        using var http = new HttpClient(manejador) { BaseAddress = new Uri("https://api.test/") };
        var cargador = new SaludoCargador(new ApiClient(http));

        var primera = cargador.CargarAsync();
        await cargador.CargarAsync();
        liberar.SetResult();
        await primera;

        Assert.Equal(1, manejador.Llamadas);
    }

    private sealed class ManejadorReintento(Task liberar) : HttpMessageHandler
    {
        public int Llamadas { get; private set; }

        protected override async Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken)
        {
            Llamadas++;
            if (Llamadas == 1)
            {
                return new HttpResponseMessage(HttpStatusCode.InternalServerError)
                {
                    Content = new StringContent("{}")
                };
            }

            await liberar;
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("""{"mensaje":"Hola"}""")
            };
        }
    }

    private sealed class ManejadorRetenido(Task liberar) : HttpMessageHandler
    {
        public int Llamadas { get; private set; }

        protected override async Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken)
        {
            Llamadas++;
            await liberar;
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("""{"mensaje":"Hola"}""")
            };
        }
    }
}
