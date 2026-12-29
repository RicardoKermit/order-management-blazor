namespace OrdersWeb.Models;
public class Customer
{
    public int Number { get; set; }
    public int Establishment { get; set; }
    public string Name { get; set; } = "";
    public string? TaxNumber { get; set; }
    public string? Email { get; set; }
    public string? Phone { get; set; }
    public string? Address { get; set; }
    public string? PostalCode { get; set; }
    public string? City { get; set; }
    public short PriceTable { get; set; }
}
