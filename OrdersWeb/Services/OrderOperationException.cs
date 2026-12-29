namespace OrdersWeb.Services;

public class OrderOperationException : Exception
{
    public OrderOperationException(string message)
        : base(message)
    {
    }

    public OrderOperationException(string message, Exception innerException)
        : base(message, innerException)
    {
    }
}