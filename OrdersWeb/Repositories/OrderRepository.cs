
using Dapper;
using Npgsql;
using OrdersWeb.Models;

namespace OrdersWeb.Repositories;

public class OrderRepository
{
    private readonly NpgsqlDataSource _dataSource;

    public OrderRepository(NpgsqlDataSource dataSource)
    {
        _dataSource = dataSource;
    }

    public async Task<IReadOnlyList<Order>> GetAllAsync()
    {
        const string sql = """
            SELECT
                bostamp AS "Stamp",
                obrano AS "Number",
                boano AS "Year",
                no AS "CustomerNumber",
                nome AS "CustomerName",
                dataobra::timestamp AS "OrderDate",
                ordered_quantity AS "OrderedQuantity",
                picked_quantity AS "PickedQuantity",
                status AS "Status"
            FROM app.v_orders
            ORDER BY dataobra DESC, obrano DESC;
            """;

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        var orders = await connection.QueryAsync<Order>(sql);

        return orders.ToList();
    }
}
