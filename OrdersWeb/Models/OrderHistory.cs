namespace OrdersWeb.Models;
public class OrderHistory
{
    public DateTime CreatedAt { get; set; }
    public string UserName { get; set; } = "";
    public string Action { get; set; } = "";
    public string? Reference { get; set; }
    public decimal? Quantity { get; set; }
    public string? Details { get; set; }
}
