namespace OrdersWeb.Models;
public class Product
{
    public string Reference { get; set; } = "";
    public string Description { get; set; } = "";
    public decimal TablePrice { get; set; }
    public decimal Stock { get; set; }
    public decimal Reserved { get; set; }
    public decimal Available { get; set; }
    public short VatCode { get; set; }
    public bool IsBlocked { get; set; }
}
public class ProductOrder
{
    public string Stamp { get; set; } = "";
    public int Number { get; set; }
    public int Year { get; set; }
    public string CustomerName { get; set; } = "";
    public DateTime OrderDate { get; set; }
    public decimal Ordered { get; set; }
    public decimal Picked { get; set; }
    public decimal Billed { get; set; }
    public decimal OwnReservation { get; set; }
}
