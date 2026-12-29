namespace OrdersWeb.Models;
public class PriceQuote
{
    public decimal? UnitPrice { get; set; }
    public string PriceOrigin { get; set; } = "";
}
public class DraftLine
{
    public string Reference { get; set; } = "";
    public string Description { get; set; } = "";
    public decimal Quantity { get; set; }
    public decimal UnitPrice { get; set; }
    public decimal? ManualPrice { get; set; }
    public string PriceOrigin { get; set; } = "";
    public decimal Available { get; set; }

    public decimal Net => Math.Round(Quantity * UnitPrice, 6, MidpointRounding.AwayFromZero);
    public decimal Gross => Math.Round(Net * 1.23m, 6, MidpointRounding.AwayFromZero);
}
