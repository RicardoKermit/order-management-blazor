using Dapper;
using Npgsql;
using OrdersWeb.Models;

namespace OrdersWeb.Repositories;
public class CustomerRepository(NpgsqlDataSource dataSource)
{
    private const string Select = """
        SELECT no AS "Number", estab AS "Establishment", nome AS "Name",
               ncont AS "TaxNumber", email AS "Email", telefone AS "Phone",
               morada AS "Address", codpost AS "PostalCode", local AS "City",
               preco AS "PriceTable"
        FROM phc.cl
        """;

    public async Task<IReadOnlyList<Customer>> SearchAsync(string search)
    {
        const string where = """
             WHERE @Search = '' OR nome ILIKE '%' || @Search || '%'
                OR no::text LIKE '%' || @Search || '%'
                OR ncont ILIKE '%' || @Search || '%'
             ORDER BY nome, no, estab LIMIT 100;
            """;
        await using var connection = await dataSource.OpenConnectionAsync();
        return (await connection.QueryAsync<Customer>(Select + " " + where,
            new { Search = search.Trim() })).ToList();
    }

    public async Task<Customer?> GetAsync(int number, int establishment)
    {
        await using var connection = await dataSource.OpenConnectionAsync();
        return await connection.QuerySingleOrDefaultAsync<Customer>(
            Select + " WHERE no = @Number AND estab = @Establishment;",
            new { Number = number, Establishment = establishment });
    }
}
