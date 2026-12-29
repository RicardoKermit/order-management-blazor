using System.Globalization;
namespace OrdersWeb.Services;
public static class Display
{
    private static readonly CultureInfo Culture = CultureInfo.GetCultureInfo("pt-PT");
    public static string Qty(decimal value) => value.ToString("0.####", Culture);
    public static string Money(decimal value) => value.ToString("N2", Culture) + " €";
    public static string UnitPrice(decimal value) => value.ToString("0.00####", Culture) + " €";
    public static string Date(DateTime value) => value.ToString("dd/MM/yyyy", Culture);
    public static string When(DateTime value) => value.ToLocalTime().ToString("dd/MM/yyyy HH:mm", Culture);
    public static string OrderLink(string stamp) => "/orders/" + Uri.EscapeDataString(stamp);
    public static string ProductLink(string reference) => "/products/" + Uri.EscapeDataString(reference);
    public static string CustomerLink(int number, int establishment) => $"/customers/{number}/{establishment}";
    public static string Status(string value) => value switch
    {
        "Open" => "Em aberto", "Partially prepared" => "Parcialmente preparada",
        "Fully prepared" => "Totalmente preparada", "Completed/Invoiced" => "Concluída/Faturada",
        _ => value
    };
    public static string StatusClass(string value) => value switch
    {
        "Open" => "tag neutral", "Partially prepared" => "tag warning",
        "Fully prepared" => "tag info", "Completed/Invoiced" => "tag success", _ => "tag neutral"
    };
    public static string Origin(string? value) => value switch
    {
        "Special" => "Especial", "Table" => "Tabela", "Manual" => "Manual", _ => "—"
    };
    public static string Action(string value) => value switch
    {
        "create" => "Criação", "pick" => "Preparação", "undo_pick" => "Correção",
        "release" => "Libertação", "close" => "Fecho", _ => value
    };
}
