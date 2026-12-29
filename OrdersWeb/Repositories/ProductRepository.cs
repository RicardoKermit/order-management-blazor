using Dapper;
using Npgsql;
using OrdersWeb.Models;

namespace OrdersWeb.Repositories;
public class ProductRepository(NpgsqlDataSource dataSource)
{
    private const string Select = """
        SELECT s.ref AS "Reference", s.design AS "Description", s.epv1 AS "TablePrice",
               COALESCE(w.stock, 0) AS "Stock", COALESCE(w.rescli, 0) AS "Reserved",
               COALESCE(w.stock, 0) - COALESCE(w.rescli, 0) AS "Available",
               s.tabiva AS "VatCode", s.bloqueado AS "IsBlocked"
        FROM phc.st s LEFT JOIN phc.sa w ON w.ref = s.ref AND w.armazem = 1
        """;

    public async Task<IReadOnlyList<Product>> SearchAsync(string search)
    {
        const string where = """
             WHERE @Search = '' OR s.ref ILIKE '%' || @Search || '%'
                OR s.design ILIKE '%' || @Search || '%'
             ORDER BY s.ref LIMIT 100;
            """;
        await using var connection = await dataSource.OpenConnectionAsync();
        return (await connection.QueryAsync<Product>(Select + " " + where,
            new { Search = search.Trim() })).ToList();
    }

    public async Task<Product?> GetAsync(string reference)
    {
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleOrDefaultAsync<Product>(
            Select + " WHERE s.ref = @Reference;", new { Reference = reference });
    }

    public async Task<PriceQuote?> GetPriceAsync(int customerNumber, int establishment, string reference)
    {
        const string sql = """
            SELECT unit_price AS "UnitPrice", price_origin AS "PriceOrigin"
            FROM app.get_price(@CustomerNumber, @Establishment, CAST(@Reference AS varchar));
            """;
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleOrDefaultAsync<PriceQuote>(sql,
            new { CustomerNumber = customerNumber, Establishment = establishment, Reference = reference });
    }

    public async Task<IReadOnlyList<ProductOrder>> GetOpenOrdersAsync(string reference)
    {
        const string sql = """
            SELECT o.bostamp AS "Stamp", o.obrano AS "Number", o.boano AS "Year",
                   o.nome AS "CustomerName", o.dataobra::timestamp AS "OrderDate",
                   l.ordered AS "Ordered", l.picked AS "Picked", l.billed AS "Billed",
                   l.own_reservation AS "OwnReservation"
            FROM app.v_order_lines l JOIN app.v_orders o ON o.bostamp = l.bostamp
            WHERE l.ref = @Reference AND o.status <> 'Completed/Invoiced'
            ORDER BY o.dataobra DESC, o.obrano DESC;
            """;
        await using var connection = await dataSource.OpenConnectionAsync();
        return (await connection.QueryAsync<ProductOrder>(sql, new { Reference = reference })).ToList();
    }
}
