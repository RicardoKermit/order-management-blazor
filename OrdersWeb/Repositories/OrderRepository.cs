using System.Data;
using System.Text.Json;
using Dapper;
using Npgsql;
using OrdersWeb.Models;

namespace OrdersWeb.Repositories;
public class OrderRepository(NpgsqlDataSource dataSource)
{
    private const string Select = """
        SELECT o.bostamp AS "Stamp", o.obrano AS "Number", o.boano AS "Year",
               o.no AS "CustomerNumber", b.estab AS "Establishment", o.nome AS "CustomerName",
               o.dataobra::timestamp AS "OrderDate", o.ordered_quantity AS "OrderedQuantity",
               o.picked_quantity AS "PickedQuantity", o.released_quantity AS "ReleasedQuantity",
               o.billed_quantity AS "BilledQuantity", o.etotaldeb AS "TotalNet",
               o.etotal AS "TotalGross", o.fechada AS "IsClosed",
               o.has_inconsistency AS "HasInconsistency", o.partially_billed AS "PartiallyBilled",
               o.status AS "Status"
        FROM app.v_orders o JOIN phc.bo b ON b.bostamp = o.bostamp
        """;

    private const string Filters = """
        WHERE (@Search = '' OR o.nome ILIKE '%' || @Search || '%'
          OR o.obrano::text LIKE '%' || @Search || '%' OR o.no::text LIKE '%' || @Search || '%')
          AND (@Status <> 'Active' OR o.status <> 'Completed/Invoiced')
          AND (@Status IN ('', 'Active') OR o.status = @Status)
          AND (CAST(@From AS date) IS NULL OR o.dataobra >= CAST(@From AS date))
          AND (CAST(@To AS date) IS NULL OR o.dataobra <= CAST(@To AS date))
        """;

    public async Task<PageResult<Order>> SearchAsync(OrderFilter filter, int page, int pageSize = 25)
    {
        var parameters = new { Search = filter.Search.Trim(), filter.Status,
            filter.From, filter.To, Limit = pageSize, Offset = (page - 1) * pageSize };
        await using var connection = await dataSource.OpenConnectionAsync();
        await using var transaction = await connection.BeginTransactionAsync(IsolationLevel.RepeatableRead);
        var total = await connection.QuerySingleAsync<long>(
            "SELECT COUNT(*) FROM app.v_orders o " + Filters, parameters, transaction);
        var orders = await connection.QueryAsync<Order>(
            Select + " " + Filters + " ORDER BY o.dataobra DESC, o.obrano DESC, o.bostamp LIMIT @Limit OFFSET @Offset;",
            parameters, transaction);
        await transaction.CommitAsync();
        return new PageResult<Order>(orders.ToList(), total);
    }

    public async Task<IReadOnlyList<Order>> GetCustomerOrdersAsync(int number, int establishment)
    {
        await using var connection = await dataSource.OpenConnectionAsync();
        return (await connection.QueryAsync<Order>(
            Select + " WHERE o.no = @Number AND b.estab = @Establishment ORDER BY o.dataobra DESC, o.obrano DESC LIMIT 20;",
            new { Number = number, Establishment = establishment })).ToList();
    }

    public async Task<OrderDetails?> GetDetailsAsync(string stamp)
    {
        const string lineSql = """
            SELECT bistamp AS "Stamp", bostamp AS "OrderStamp", ref AS "Reference",
                   design AS "Description", armazem AS "Warehouse", ordered AS "OrderedQuantity",
                   picked AS "PickedQuantity", released AS "ReleasedQuantity", billed AS "BilledQuantity",
                   remaining_to_pick AS "RemainingToPick", remaining_to_release AS "RemainingToRelease",
                   warehouse_stock AS "WarehouseStock", warehouse_reserved AS "WarehouseReserved",
                   available_for_line AS "AvailableForLine", unit_price AS "UnitPrice",
                   price_origin AS "PriceOrigin", inconsistent AS "IsInconsistent"
            FROM app.v_order_lines WHERE bostamp = @Stamp ORDER BY ref, bistamp;
            """;
        const string historySql = """
            SELECT created_at AS "CreatedAt", user_name AS "UserName", action AS "Action",
                   reference AS "Reference", quantity AS "Quantity", details AS "Details"
            FROM (
                SELECT p.created_at, COALESCE(u.display_name, 'Unknown') AS user_name,
                       CASE WHEN p.delta < 0 THEN 'undo_pick' ELSE 'pick' END AS action,
                       b.ref AS reference, p.delta AS quantity, NULL::text AS details
                FROM app.pick_events p JOIN phc.bi b ON b.bistamp = p.bistamp
                LEFT JOIN app.users u ON u.id = p.user_id WHERE b.bostamp = @Stamp
                UNION ALL
                SELECT r.created_at, COALESCE(u.display_name, 'Unknown'), 'release',
                       b.ref, r.quantity, NULL::text
                FROM app.release_events r JOIN phc.bi b ON b.bistamp = r.bistamp
                LEFT JOIN app.users u ON u.id = r.user_id WHERE b.bostamp = @Stamp
                UNION ALL
                SELECT c.created_at, COALESCE(u.display_name, 'Unknown'), 'close',
                       NULL::varchar, NULL::numeric, c.reason
                FROM app.order_closures c LEFT JOIN app.users u ON u.id = c.user_id
                WHERE c.bostamp = @Stamp
                UNION ALL
                SELECT a.created_at, COALESCE(u.display_name, 'Unknown'), 'create',
                       NULL::varchar, NULL::numeric, NULL::text
                FROM app.audit_log a LEFT JOIN app.users u ON u.id = a.user_id
                WHERE a.entity_id = @Stamp AND a.entity_type = 'order' AND a.action = 'create'
            ) history ORDER BY created_at DESC, action, reference;
            """;
        await using var connection = await dataSource.OpenConnectionAsync();
        await using var transaction = await connection.BeginTransactionAsync(IsolationLevel.RepeatableRead);
        var parameters = new { Stamp = stamp };
        var order = await connection.QuerySingleOrDefaultAsync<Order>(
            Select + " WHERE o.bostamp = @Stamp;", parameters, transaction);
        if (order is null)
        {
            await transaction.CommitAsync();
            return null;
        }
        var lines = (await connection.QueryAsync<OrderLine>(lineSql, parameters, transaction)).ToList();
        var history = (await connection.QueryAsync<OrderHistory>(historySql, parameters, transaction)).ToList();
        await transaction.CommitAsync();
        return new OrderDetails(order, lines, history);
    }

    public async Task<decimal> PickLineAsync(string stamp, int userId, decimal quantity)
    {
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleAsync<decimal>(
            "SELECT app.pick_line(CAST(@Stamp AS varchar), @UserId, @Quantity);",
            new { Stamp = stamp, UserId = userId, Quantity = quantity });
    }

    public async Task<decimal> ReleaseLineAsync(string stamp, int userId, decimal quantity)
    {
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleAsync<decimal>(
            "SELECT app.release_line(CAST(@Stamp AS varchar), @UserId, @Quantity);",
            new { Stamp = stamp, UserId = userId, Quantity = quantity });
    }

    public async Task<decimal> ReleaseOrderAsync(string stamp, int userId, IReadOnlyList<OrderLine> lines)
    {
        var json = JsonSerializer.Serialize(lines.Select(line => new
        {
            stamp = line.Stamp, quantity = line.RemainingToRelease
        }));
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleAsync<decimal>(
            "SELECT app.release_order(CAST(@Stamp AS varchar), @UserId, CAST(@Json AS jsonb));",
            new { Stamp = stamp, UserId = userId, Json = json });
    }

    public async Task CloseOrderAsync(string stamp, int userId, string? reason)
    {
        await using var connection = await dataSource.OpenConnectionAsync();
        await connection.ExecuteAsync(
            "SELECT app.close_order(CAST(@Stamp AS varchar), @UserId, CAST(@Reason AS text));",
            new { Stamp = stamp, UserId = userId, Reason = reason });
    }

    public async Task<string> CreateAsync(int customerNumber, int establishment, DateTime date,
        int userId, IReadOnlyList<DraftLine> lines)
    {
        var json = JsonSerializer.Serialize(lines.Select(line => new
        {
            @ref = line.Reference, quantity = line.Quantity, manual_price = line.ManualPrice,
            expected_price = line.UnitPrice, expected_origin = line.PriceOrigin
        }));
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleAsync<string>(
            "SELECT app.create_order(@CustomerNumber, @Establishment, CAST(@Date AS date), @UserId, CAST(@Json AS jsonb));",
            new { CustomerNumber = customerNumber, Establishment = establishment,
                Date = DateTime.SpecifyKind(date.Date, DateTimeKind.Unspecified), UserId = userId, Json = json });
    }
}
