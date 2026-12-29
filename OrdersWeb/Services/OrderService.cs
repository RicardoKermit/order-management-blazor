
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

    public async Task<decimal> ApplyLineActionAsync(
        string stamp,
        OrderLineAction action,
        decimal quantity)
    {
        if (!_environment.IsDevelopment())
        {
            throw new OrderOperationException(
                "Esta operação só está disponível em desenvolvimento.");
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
            return action switch
            {
                OrderLineAction.Pick =>
                    await _repository.PickLineAsync(
                        stamp, DemoUserId, quantity),

                OrderLineAction.UndoPick =>
                    await _repository.PickLineAsync(
                        stamp, DemoUserId, -quantity),

                OrderLineAction.Release =>
                    await _repository.ReleaseLineAsync(
                        stamp, DemoUserId, quantity),

                _ => throw new OrderOperationException(
                    "Operação desconhecida.")
            };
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
                "Release exceeds prepared quantity" =>
                    "A quantidade a libertar ultrapassa a preparação disponível.",
                "Quantity must be positive" =>
                    "A quantidade tem de ser positiva.",
                _ => "Não foi possível efetuar a operação."
            };

            throw new OrderOperationException(message, ex);
        }
    }


    public async Task CloseOrderAsync(
        string stamp,
        string? reason,
        bool confirmed)
    {
        if (!_environment.IsDevelopment())
        {
            throw new OrderOperationException(
                "Esta operação só está disponível em desenvolvimento.");
        }

        if (string.IsNullOrWhiteSpace(stamp))
        {
            throw new OrderOperationException(
                "A encomenda é inválida.");
        }

        if (!confirmed)
        {
            throw new OrderOperationException(
                "É necessário confirmar o fecho da encomenda.");
        }

        reason = string.IsNullOrWhiteSpace(reason)
            ? null
            : reason.Trim();

        try
        {
            await _repository.CloseOrderAsync(
                stamp,
                DemoUserId,
                reason);
        }
        catch (PostgresException ex) when (ex.SqlState == "P0001")
        {
            var message = ex.MessageText switch
            {
                "Order not found" => "Encomenda não encontrada.",
                "Order already closed" => "A encomenda já está fechada.",
                "User not active" => "O utilizador não está ativo.",
                "Reason is required when closing an incomplete order" =>
                    "É obrigatório indicar o motivo para fechar uma encomenda incompleta.",
                _ => "Não foi possível fechar a encomenda."
            };

            throw new OrderOperationException(message, ex);
        }
    }

}
