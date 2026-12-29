using OrdersWeb.Models;
using OrdersWeb.Repositories;

namespace OrdersWeb.Services;
public class CatalogService(CustomerRepository customers, ProductRepository products, OrderRepository orders)
{
    public Task<IReadOnlyList<Customer>> SearchCustomersAsync(string search) => customers.SearchAsync(search);
    public Task<Customer?> GetCustomerAsync(int number, int establishment) => customers.GetAsync(number, establishment);
    public Task<IReadOnlyList<Order>> GetCustomerOrdersAsync(int number, int establishment) =>
        orders.GetCustomerOrdersAsync(number, establishment);
    public Task<IReadOnlyList<Product>> SearchProductsAsync(string search) => products.SearchAsync(search);
    public Task<Product?> GetProductAsync(string reference) => products.GetAsync(reference);
    public Task<PriceQuote?> GetPriceAsync(int number, int establishment, string reference) =>
        products.GetPriceAsync(number, establishment, reference);
    public Task<IReadOnlyList<ProductOrder>> GetOpenProductOrdersAsync(string reference) =>
        products.GetOpenOrdersAsync(reference);
}
