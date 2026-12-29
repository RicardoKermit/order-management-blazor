namespace OrdersWeb.Models;

public class OrderLine
{
    public string Stamp { get; set; } = "";
    public string OrderStamp { get; set; } = "";
    public string Reference { get; set; } = "";
    public string Description { get; set; } = "";
    public int Warehouse { get; set; }
    public decimal OrderedQuantity { get; set; }
    public decimal PickedQuantity { get; set; }
    public decimal ReleasedQuantity { get; set; }
    public decimal BilledQuantity { get; set; }
    public decimal RemainingToPick { get; set; }
    public decimal RemainingToRelease { get; set; }
    public decimal WarehouseStock { get; set; }
    public decimal WarehouseReserved { get; set; }
    public decimal AvailableForLine { get; set; }
    public decimal UnitPrice { get; set; }
    public string? PriceOrigin { get; set; }
    public bool IsInconsistent { get; set; }
}
