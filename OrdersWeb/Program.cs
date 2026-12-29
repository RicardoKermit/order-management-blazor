using OrdersWeb.Components;
using Npgsql;
using Dapper;
using OrdersWeb.Repositories;
using OrdersWeb.Services;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

var connectionString =
    builder.Configuration.GetConnectionString("OrdersDb")
    ?? throw new InvalidOperationException(
        "Database connection string is missing.");

builder.Services.AddSingleton<NpgsqlDataSource>(_ =>
    NpgsqlDataSource.Create(connectionString));

builder.Services.AddScoped<OrderRepository>();
builder.Services.AddScoped<OrderService>();

var app = builder.Build();

// Configure the HTTP request pipeline.
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error", createScopeForErrors: true);
    // The default HSTS value is 30 days. You may want to change this for production scenarios, see https://aka.ms/aspnetcore-hsts.
    app.UseHsts();
}
app.UseStatusCodePagesWithReExecute("/not-found", createScopeForStatusCodePages: true);
app.UseHttpsRedirection();

app.UseAntiforgery();

app.MapStaticAssets();
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();


if (app.Environment.IsDevelopment())
{
    app.MapGet("/db-test", async (NpgsqlDataSource dataSource) =>
    {
        await using var connection =
            await dataSource.OpenConnectionAsync();

        const string sql = "SELECT COUNT(*) FROM app.v_orders;";

        var total = await connection.ExecuteScalarAsync<long>(sql);

        return Results.Ok(new
        {
            Connected = true,
            TotalOrders = total
        });
    });
}


app.Run();
