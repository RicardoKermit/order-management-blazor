using Microsoft.AspNetCore.Hosting;
using Npgsql;
using OrdersWeb.Models;
using OrdersWeb.Repositories;

namespace OrdersWeb.Services;
public class OrderService(OrderRepository repository, IWebHostEnvironment environment, IConfiguration configuration)
{
    private int DemoUserId => configuration.GetValue("Lab:DemoUserId", 1);

    public Task<PageResult<Order>> SearchAsync(OrderFilter filter, int page, int pageSize = 25)
    {
        if (filter.From is not null && filter.To is not null && filter.From > filter.To)
            throw new OrderOperationException("A data inicial é posterior à data final.");
        return repository.SearchAsync(filter, Math.Max(1, page), Math.Clamp(pageSize, 1, 100));
    }

    public Task<OrderDetails?> GetDetailsAsync(string stamp) => repository.GetDetailsAsync(stamp);

    public async Task<decimal> ApplyLineActionAsync(string stamp, OrderLineAction action, decimal quantity)
    {
        EnsureDevelopment();
        if (string.IsNullOrWhiteSpace(stamp) || quantity <= 0 || decimal.Round(quantity, 4) != quantity)
            throw new OrderOperationException("Introduz uma quantidade positiva com até quatro casas decimais.");
        try
        {
            return action switch
            {
                OrderLineAction.Pick => await repository.PickLineAsync(stamp, DemoUserId, quantity),
                OrderLineAction.UndoPick => await repository.PickLineAsync(stamp, DemoUserId, -quantity),
                OrderLineAction.Release => await repository.ReleaseLineAsync(stamp, DemoUserId, quantity),
                _ => throw new OrderOperationException("Operação desconhecida.")
            };
        }
        catch (PostgresException ex) when (ex.SqlState == "P0001") { throw MapError(ex); }
    }

    public async Task<decimal> ReleaseOrderAsync(string stamp, IReadOnlyList<OrderLine> lines)
    {
        EnsureDevelopment();
        if (lines.Count == 0)
            throw new OrderOperationException("Não existem quantidades por libertar.");
        try { return await repository.ReleaseOrderAsync(stamp, DemoUserId, lines); }
        catch (PostgresException ex) when (ex.SqlState == "P0001") { throw MapError(ex); }
    }

    public async Task CloseOrderAsync(string stamp, string? reason, bool confirmed)
    {
        EnsureDevelopment();
        if (!confirmed || string.IsNullOrWhiteSpace(stamp))
            throw new OrderOperationException("Confirma o fecho da encomenda.");
        try
        {
            await repository.CloseOrderAsync(stamp, DemoUserId,
                string.IsNullOrWhiteSpace(reason) ? null : reason.Trim());
        }
        catch (PostgresException ex) when (ex.SqlState == "P0001") { throw MapError(ex); }
    }

    public async Task<string> CreateAsync(Customer customer, DateTime date, IReadOnlyList<DraftLine> lines)
    {
        EnsureDevelopment();
        if (lines.Count is < 1 or > 200)
            throw new OrderOperationException("Adiciona entre 1 e 200 artigos.");
        if (lines.Any(l => l.Quantity <= 0 || l.Quantity > 9999999999.999m || decimal.Round(l.Quantity, 3) != l.Quantity
            || l.UnitPrice <= 0 || l.UnitPrice > 9999999999999.999999m || decimal.Round(l.UnitPrice, 6) != l.UnitPrice))
            throw new OrderOperationException("Confirma as quantidades e os preços das linhas.");
        if (lines.Sum(l => l.Gross) > 9999999999999.999999m)
            throw new OrderOperationException("O total ultrapassa o limite do laboratório.");
        if (lines.Select(l => l.Reference).Distinct(StringComparer.Ordinal).Count() != lines.Count)
            throw new OrderOperationException("Existe uma referência repetida.");
        try { return await repository.CreateAsync(customer.Number, customer.Establishment, date, DemoUserId, lines); }
        catch (PostgresException ex) when (ex.SqlState == "P0001") { throw MapError(ex); }
    }

    private void EnsureDevelopment()
    {
        if (!environment.IsDevelopment())
            throw new OrderOperationException("As escritas do laboratório só estão disponíveis em desenvolvimento.");
    }

    private static OrderOperationException MapError(PostgresException ex)
    {
        var message = ex.MessageText switch
        {
            "Order line not found" => "Linha não encontrada.",
            "Order is cancelled or missing" => "A encomenda foi anulada ou não existe.",
            "Order is closed" => "A encomenda está fechada.",
            "Order not found" => "Encomenda não encontrada.",
            "Order already closed" => "A encomenda já está fechada.",
            "User not active" => "O utilizador de demonstração não está ativo.",
            "Inconsistent line" => "A linha apresenta inconsistências.",
            "Pick quantity outside allowed range" => "A quantidade ultrapassa o limite permitido.",
            "Release selection changed" => "As quantidades foram alteradas. Atualiza a encomenda antes de repetir.",
            "Release exceeds prepared quantity" => "A quantidade excede o que está preparado e ainda não libertado.",
            "Reason is required when closing an incomplete order" => "É obrigatório indicar o motivo do fecho.",
            "Customer not found" => "Cliente não encontrado.",
            var s when s.StartsWith("Price changed:") => "O preço foi alterado. Atualiza a linha antes de gravar.",
            var s when s.StartsWith("Valid price required:") => "É necessário indicar um preço válido.",
            var s when s.StartsWith("Product not found or blocked:") => "Um artigo está bloqueado ou deixou de existir.",
            var s when s.StartsWith("Unsupported VAT code:") => "Existe um código de IVA não suportado pelo laboratório.",
            _ => "A regra de negócio não permitiu concluir a operação."
        };
        return new OrderOperationException(message, ex);
    }
}
