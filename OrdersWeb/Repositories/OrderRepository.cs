
using Dapper;
using Npgsql;
using OrdersWeb.Models;

namespace OrdersWeb.Repositories;

public class OrderRepository
{
    private readonly NpgsqlDataSource _dataSource;

    private const string OrderSelect = """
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
        """;

    public OrderRepository(NpgsqlDataSource dataSource)
    {
        _dataSource = dataSource;
    }

    public async Task<IReadOnlyList<Order>> GetAllAsync()
    {
        var sql = OrderSelect +
            " ORDER BY dataobra DESC, obrano DESC;";

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        var orders = await connection.QueryAsync<Order>(sql);

        return orders.ToList();
    }

    public async Task<Order?> GetByStampAsync(string stamp)
    {
        var sql = OrderSelect +
            " WHERE bostamp = @Stamp;";

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        return await connection.QuerySingleOrDefaultAsync<Order>(
            sql,
            new { Stamp = stamp });
    }

    public async Task<IReadOnlyList<OrderLine>> GetLinesAsync(string stamp)
    {
        const string sql = """
            SELECT
                bistamp AS "Stamp",
                bostamp AS "OrderStamp",
                ref AS "Reference",
                design AS "Description",
                armazem AS "Warehouse",
                ordered AS "OrderedQuantity",
                picked AS "PickedQuantity",
                released AS "ReleasedQuantity",
                billed AS "BilledQuantity",
                remaining_to_pick AS "RemainingToPick",
                remaining_to_release AS "RemainingToRelease",
                warehouse_stock AS "WarehouseStock",
                available_for_line AS "AvailableForLine",
                unit_price AS "UnitPrice",
                price_origin AS "PriceOrigin",
                inconsistent AS "IsInconsistent"
            FROM app.v_order_lines
            WHERE bostamp = @Stamp
            ORDER BY ref, bistamp;
            """;

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        var lines = await connection.QueryAsync<OrderLine>(
            sql,
            new { Stamp = stamp });

        return lines.ToList();
    }

    public async Task<decimal> PickLineAsync(
    string stamp,
    int userId,
    decimal quantity)
    {
        const string sql = """
        SELECT app.pick_line(
            @Stamp,
            @UserId,
            @Quantity
        );
        """;

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        return await connection.QuerySingleAsync<decimal>(
            sql,
            new
            {
                Stamp = stamp,
                UserId = userId,
                Quantity = quantity
            });
    }


    public async Task<decimal> ReleaseLineAsync(
        string stamp,
        int userId,
        decimal quantity)
    {
        const string sql = """
        SELECT app.release_line(
            @Stamp,
            @UserId,
            @Quantity
        );
        """;

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        return await connection.QuerySingleAsync<decimal>(
            sql,
            new
            {
                Stamp = stamp,
                UserId = userId,
                Quantity = quantity
            });
    }

    public async Task CloseOrderAsync(
    string stamp,
    int userId,
    string? reason)
    {
        const string sql = """
        SELECT app.close_order(
            @Stamp,
            @UserId,
            @Reason
        );
        """;

        await using var connection =
            await _dataSource.OpenConnectionAsync();

        await connection.ExecuteAsync(
            sql,
            new
            {
                Stamp = stamp,
                UserId = userId,
                Reason = reason
            });
    }

}
