
using Microsoft.AspNetCore.Hosting;
using Npgsql;
using OrdersWeb.Models;
using OrdersWeb.Repositories;

namespace OrdersWeb.Services;

public class OrderService
{
    private readonly OrderRepository _repository;
    private readonly IWebHostEnvironment _environment;

    private const int DemoUserId = 1;

    public OrderService(
        OrderRepository repository,
        IWebHostEnvironment environment)
    {
        _repository = repository;
        _environment = environment;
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

    public async Task<decimal> PickLineAsync(
        string stamp,
        decimal quantity)
    {
        if (!_environment.IsDevelopment())
        {
            throw new OrderOperationException(
                "A preparação de teste só está disponível em desenvolvimento.");
        }

        if (string.IsNullOrWhiteSpace(stamp))
        {
            throw new OrderOperationException(
                "A linha da encomenda é inválida.");
        }

        if (quantity <= 0 || decimal.Round(quantity, 4) != quantity)
        {
            throw new OrderOperationException(
                "Introduz uma quantidade positiva com até quatro casas decimais.");
        }

        try
        {
            return await _repository.PickLineAsync(
                stamp,
                DemoUserId,
                quantity);
        }
        catch (PostgresException ex) when (ex.SqlState == "P0001")
        {
            var message = ex.MessageText switch
            {
                "Order line not found" => "Linha não encontrada.",
                "Order is closed" => "A encomenda está fechada.",
                "User not active" => "O utilizador não está ativo.",
                "Inconsistent line" => "A linha apresenta inconsistências.",
                "Pick quantity outside allowed range" =>
                    "A quantidade ultrapassa o limite permitido.",
                _ => "Não foi possível preparar o artigo."
            };

            throw new OrderOperationException(message, ex);
        }
    }
}
