
namespace OrdersWeb.Models;

public class Order
{
    public string Stamp { get; set; } = string.Empty;
    public int Number { get; set; }
    public int Year { get; set; }
    public int CustomerNumber { get; set; }
    public string CustomerName { get; set; } = string.Empty;
    public DateTime OrderDate { get; set; }
    public decimal OrderedQuantity { get; set; }
    public decimal PickedQuantity { get; set; }
    public string Status { get; set; } = string.Empty;
}
