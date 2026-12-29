
using OrdersWeb.Models;
using OrdersWeb.Repositories;

namespace OrdersWeb.Services;

public class OrderService
{
    private readonly OrderRepository _repository;

    public OrderService(OrderRepository repository)
    {
        _repository = repository;
    }

    public async Task<IReadOnlyList<Order>> GetAllAsync()
    {
        return await _repository.GetAllAsync();
    }

    public async Task<Order?> GetByStampAsync(string stamp)
    {
        return await _repository.GetByStampAsync(stamp);
    }

    public async Task<IReadOnlyList<OrderLine>> GetLinesAsync(string stamp)
    {
        return await _repository.GetLinesAsync(stamp);
    }
}
