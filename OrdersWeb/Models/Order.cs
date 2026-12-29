namespace OrdersWeb.Models;

public class Order
{
    public string Stamp { get; set; } = "";
    public int Number { get; set; }
    public int Year { get; set; }
    public int CustomerNumber { get; set; }
    public int Establishment { get; set; }
    public string CustomerName { get; set; } = "";
    public DateTime OrderDate { get; set; }
    public decimal OrderedQuantity { get; set; }
    public decimal PickedQuantity { get; set; }
    public decimal ReleasedQuantity { get; set; }
    public decimal BilledQuantity { get; set; }
    public decimal TotalNet { get; set; }
    public decimal TotalGross { get; set; }
    public bool IsClosed { get; set; }
    public bool HasInconsistency { get; set; }
    public bool PartiallyBilled { get; set; }
    public string Status { get; set; } = "";
}
