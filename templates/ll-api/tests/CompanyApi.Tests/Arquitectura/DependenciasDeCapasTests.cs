using System.Xml.Linq;

namespace CompanyApi.Tests.Arquitectura;

/// <summary>
/// Bloquea dependencias prohibidas entre capas: Domain no referencia a nadie,
/// Application solo referencia Domain, Infrastructure referencia Application y
/// Domain pero nunca el host, y la API compone Application e Infrastructure.
/// </summary>
public sealed class DependenciasDeCapasTests
{
    private static readonly string NombreApi = typeof(Program).Assembly.GetName().Name
        ?? throw new InvalidOperationException("La API de prueba no tiene nombre de ensamblado.");

    private static readonly string Prefijo = NombreApi[..^".Api".Length];

    [Fact]
    public void Dominio_no_referencia_otros_proyectos_ni_paquetes()
    {
        Assert.Empty(ReferenciasDeProyecto("Domain"));
        Assert.Empty(ReferenciasProhibidas("Domain"));
    }

    [Fact]
    public void Aplicacion_solo_referencia_dominio()
    {
        var referencia = Assert.Single(ReferenciasDeProyecto("Application"));

        Assert.Equal($"{Prefijo}.Domain", referencia);
        Assert.Empty(ReferenciasProhibidas("Application"));
    }

    [Fact]
    public void Infraestructura_referencia_aplicacion_y_dominio_pero_no_al_host()
    {
        var referencias = ReferenciasDeProyecto("Infrastructure");

        Assert.Equal(2, referencias.Count);
        Assert.Contains($"{Prefijo}.Application", referencias);
        Assert.Contains($"{Prefijo}.Domain", referencias);
        Assert.DoesNotContain($"{Prefijo}.Api", referencias);
    }

    [Fact]
    public void Api_compone_aplicacion_e_infraestructura()
    {
        var referencias = ReferenciasDeProyecto("Api");

        Assert.Contains($"{Prefijo}.Application", referencias);
        Assert.Contains($"{Prefijo}.Infrastructure", referencias);
    }

    private static List<string> ReferenciasDeProyecto(string capa)
    {
        return ReferenciasDeElemento(capa, "ProjectReference")
            .Select(include => Path.GetFileNameWithoutExtension(include.Replace('\\', '/')))
            .ToList();
    }

    private static List<string> ReferenciasProhibidas(string capa)
    {
        return ReferenciasDeElemento(capa, "PackageReference", "Reference", "FrameworkReference");
    }

    private static List<string> ReferenciasDeElemento(string capa, params string[] tipos)
    {
        var documento = XDocument.Load(RutaDeProyecto(capa));

        return documento.Descendants()
            .Where(elemento => tipos.Contains(elemento.Name.LocalName))
            .Select(elemento => (string?)elemento.Attribute("Include") ?? string.Empty)
            .ToList();
    }

    private static string RutaDeProyecto(string capa)
    {
        var directorio = Path.Combine(RaizDelRepositorio(), "src");
        var nombre = $"{Prefijo}.{capa}.csproj";
        var rutas = Directory.EnumerateFiles(directorio, nombre, SearchOption.AllDirectories).ToList();

        return Assert.Single(rutas);
    }

    private static string RaizDelRepositorio()
    {
        var directorio = new DirectoryInfo(AppContext.BaseDirectory);
        while (directorio is not null)
        {
            if (Directory.EnumerateFiles(directorio.FullName, "*.slnx").Any() &&
                Directory.Exists(Path.Combine(directorio.FullName, "src")))
            {
                return directorio.FullName;
            }

            directorio = directorio.Parent;
        }

        throw new InvalidOperationException("No se encontró la raíz del repositorio desde el directorio de pruebas.");
    }
}
