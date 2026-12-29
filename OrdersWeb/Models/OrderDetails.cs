namespace OrdersWeb.Models;
public record OrderDetails(Order Header, IReadOnlyList<OrderLine> Lines, IReadOnlyList<OrderHistory> History);
public record PageResult<T>(IReadOnlyList<T> Items, long Total);
public class OrderFilter
{
    public string Search { get; set; } = "";
    public string Status { get; set; } = "Active";
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
}
