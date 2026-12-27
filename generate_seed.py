from datetime import date, datetime, timedelta
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
import random

rng = random.Random(20261115)
root = Path(__file__).parent
out = root / 'db/init/01_seed.sql'
Q = Decimal


def quote(value):
    if value is None:
        return 'NULL'
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, (int, float, Decimal)):
        return str(value)
    return "'" + str(value).replace("'", "''") + "'"


def insert(table, columns, rows, batch=250):
    parts = []
    for start in range(0, len(rows), batch):
        values = ',\n'.join('    (' + ', '.join(quote(v) for v in row) + ')' for row in rows[start:start + batch])
        parts.append(f'INSERT INTO {table} ({", ".join(columns)}) VALUES\n{values};\n')
    return '\n'.join(parts)


customers = [
    ('NorteByte', 'Braga'), ('Vale Digital', 'Guimarães'), ('Atlas Office', 'Porto'),
    ('TechRibeiro', 'Barcelos'), ('Mercado do Norte', 'Viana do Castelo'),
    ('Ponto Informático', 'Matosinhos'), ('Boreal Serviços', 'Maia'),
    ('Solaris Business', 'Vila Nova de Gaia'), ('Litoral Consultores', 'Aveiro'),
    ('Horizonte Sistemas', 'Trofa'), ('Delta Solutions', 'Famalicão'),
    ('Rio Verde', 'Póvoa de Varzim'), ('Oficina Nove', 'Vila do Conde'),
    ('Ponte Data', 'Paredes'), ('Sete Colinas', 'Lisboa'),
    ('Lusitânia Demo', 'Leiria'), ('Prisma Ensino', 'Coimbra'),
    ('CentroPlan', 'Viseu'), ('Lagoa Net', 'Faro'), ('Alfa Gestão', 'Santo Tirso'),
    ('Orion Demo', 'Porto'), ('Nova Rede', 'Valongo'),
    ('Rota Business', 'Gondomar'), ('Pixel Norte', 'Braga'),
]

names = [
    ('Desktop Office i5', 749), ('Desktop Office i7', 1049), ('Desktop Mini i5', 689),
    ('Laptop Business 14', 899), ('Laptop Business 15', 999), ('Laptop Pro 16', 1399),
    ('Workstation Tower', 1899), ('Workstation Mobile', 2199),
    ('Server Tower Entry', 2599), ('Server Rack 1U', 3899), ('Server Rack 2U', 4999),
    ('UPS 700 VA', 119), ('UPS 1500 VA', 329), ('UPS Rack 2200 VA', 899),
    ('SSD NVMe 500 GB', 69), ('SSD NVMe 1 TB', 109), ('SSD SATA 2 TB', 169),
    ('RAM DDR4 16 GB', 55), ('RAM DDR5 32 GB', 129),
    ('Switch 8 Ports', 79), ('Switch 24 Ports', 289), ('Switch PoE 24 Ports', 529),
    ('Access Point WiFi 6', 159), ('Router Business', 299),
    ('SFP 1G', 39), ('SFP+ 10G', 119), ('Fiber Patch Cord', 17),
    ('Cat6 Cable 3m', 9), ('Cat6 Cable 10m', 18),
    ('Keyboard USB', 22), ('Mouse Wireless', 29), ('Dock USB-C', 139),
    ('Monitor 24 Full HD', 149), ('Monitor 27 QHD', 279), ('Monitor 32 4K', 499),
    ('Printer Mono Laser', 229), ('Printer Color Laser', 449),
    ('NAS 2 Bays', 399), ('NAS 4 Bays', 749), ('NAS HDD 8 TB', 239),
    ('Backup External 4 TB', 129), ('Webcam Full HD', 49),
    ('Headset Office', 69), ('Conference Speaker', 169),
    ('Firewall Appliance', 799), ('Rack Cabinet 12U', 349),
    ('PDU 8 Outlets', 65), ('RAID Controller', 599),
]

sql = ["BEGIN;\n", "INSERT INTO phc.ts (ndos, nmdos, rescli, stocks) VALUES (1, 'Encomenda de Cliente', true, false);\n"]

clients = []
for i, (name, city) in enumerate(customers, 1):
    clients.append((i, 0, name + ' (Demo)', f'TEST-NIF-{i:04d}', f'contact{i:02d}@example.test',
                    '000000000', f'Rua de Teste {i}', f'0000-{i:03d}', city, 1))
sql.append(insert('phc.cl', ['no', 'estab', 'nome', 'ncont', 'email', 'telefone', 'morada', 'codpost', 'local', 'preco'], clients))

items = []
stock = {}
for i, (name, base) in enumerate(names, 1):
    ref = f'DEMO-{i:04d}'
    qty = Q(rng.choice([0, 1, 2, 3, 5, 9, 16, 22, 35, 60, 100]))
    stock[ref] = qty
    price = Q(str(base)).quantize(Q('0.000001'))
    items.append((ref, name, price, price, qty, Q('0.000'), 1, False))
sql.append(insert('phc.st', ['ref', 'design', 'epv1', 'pv1', 'stock', 'qttcli', 'tabiva', 'bloqueado'], items))
sql.append(insert('phc.sa', ['ref', 'armazem', 'stock', 'rescli'], [(ref, 1, qty, Q(0)) for ref, qty in stock.items()]))

users = [(i, f'worker{i}', f'Demo Worker {i}', 'demo-local-only', True) for i in range(1, 6)]
for user_id, username, display_name, password, enabled in users:
    sql.append(f"INSERT INTO app.users (id, username, display_name, password_hash, is_active) "
               f"VALUES ({user_id}, {quote(username)}, {quote(display_name)}, crypt({quote(password)}, gen_salt('bf')), true);\n")
sql.append("SELECT setval(pg_get_serial_sequence('app.users','id'), (SELECT MAX(id) FROM app.users));\n")

specials = []
for client_no in range(1, 13):
    for item_index in [2, 5, 12, 19, 30]:
        ref = f'DEMO-{item_index:04d}'
        specials.append((client_no, ref, (Q(names[item_index-1][1]) * Q('0.90')).quantize(Q('0.000001'))))
sql.append(insert('app.special_prices', ['client_no', 'ref', 'price'], specials))

orders = []
order2 = []
order3 = []
lines = []
line2 = []
line_prices = []
picks = []
releases = []
closures = []
inv_headers = []
inv_lines = []
audit = []
reservations = {ref: Q(0) for ref in stock}
line_count = 0
invoice_count = 0
invoice_line_count = 0
base_date = date(2026, 10, 1)

for o in range(1, 61):
    bst = f'BO2026{o:019d}'
    customer_no = (o * 7 % 24) + 1
    order_date = base_date + timedelta(days=o % 45)
    status_bucket = ('open' if o <= 14 else
                     'partial' if o <= 28 else
                     'prepared' if o <= 40 else
                     'partial_billed' if o <= 48 else
                     'billed' if o <= 54 else 'closed_pending')
    count = 2 + o % 3
    chosen = rng.sample(range(1, len(names) + 1), count)
    net = Q(0)
    gross = Q(0)
    created_lines = []
    is_closed = status_bucket in ('billed', 'closed_pending')
    for j, item_index in enumerate(chosen):
        line_count += 1
        li = f'BI2026{line_count:019d}'
        ref = f'DEMO-{item_index:04d}'
        qty = Q(rng.randint(1, 8))
        price = Q(names[item_index-1][1])
        origin = 'Table'
        if (customer_no, ref) in {(r[0], r[1]) for r in specials}:
            price *= Q('0.9')
            origin = 'Special'
        elif item_index % 13 == 0:
            price *= Q('1.03')
            origin = 'Manual'
        price = price.quantize(Q('0.000001'))
        line_net = qty * price
        net += line_net
        gross += (line_net * Q('1.23')).quantize(Q('0.000001'))

        picked = Q(0)
        released = Q(0)
        billed = Q(0)
        if status_bucket == 'partial':
            picked = Q(max(1, int(qty) // 2)) if j == 0 else Q(0)
        elif status_bucket == 'prepared':
            picked = qty
        elif status_bucket == 'partial_billed':
            picked = qty
            released = Q(max(1, int(qty) // 2))
            billed = released if j % 2 == 0 else Q(0)
        elif status_bucket == 'billed':
            picked = released = billed = qty
        elif status_bucket == 'closed_pending':
            picked = qty if j == 0 else Q(0)
            released = billed = Q(0)

        lines.append((li, bst, ref, names[item_index-1][0], qty, billed,
                      price, line_net, 1, Q('23.00'), 1, True, False, False, None))
        line2.append((li,))
        line_prices.append((li, origin))
        created_lines.append((li, ref, billed))
        if picked:
            picks.append((li, 1 + (o + j) % 5, picked, (order_date + timedelta(days=1)).isoformat() + ' 10:15:00+00'))
            audit.append((1 + (o + j) % 5, 'pick', 'order_line', li, '{}'))
        if released:
            releases.append((li, 1 + (o + j + 1) % 5, released, (order_date + timedelta(days=2)).isoformat() + ' 11:25:00+00'))
            audit.append((1 + (o + j + 1) % 5, 'release', 'order_line', li, '{}'))
        if not is_closed:
            reservations[ref] += qty - billed

    orders.append((bst, 1, 'Encomenda de Cliente', 2026, o, customer_no, 0,
                   customers[customer_no-1][0] + ' (Demo)', order_date.isoformat(), net, gross, is_closed))
    order2.append((bst, False))
    order3.append((bst,))
    audit.append((1 + o % 5, 'create', 'order', bst, '{}'))
    if status_bucket == 'closed_pending':
        closures.append((bst, 1 + o % 5, 'Partial fulfillment accepted for demo',
                         (order_date + timedelta(days=3)).isoformat() + ' 15:00:00+00'))
        audit.append((1 + o % 5, 'close', 'order', bst, '{}'))
    if status_bucket in ('partial_billed', 'billed'):
        invoice_count += 1
        ftst = f'FT2026{invoice_count:019d}'
        total_invoice = Q(0)
        for li, ref, billed in created_lines:
            if billed > 0:
                invoice_line_count += 1
                fis = f'FI2026{invoice_line_count:019d}'
                inv_lines.append((fis, ftst, li, ref, billed))
                l = next(row for row in lines if row[0] == li)
                total_invoice += billed * l[6] * Q('1.23')
        inv_headers.append((ftst, 1000+invoice_count, 1, 'Fatura Demo', customer_no,
                            (order_date + timedelta(days=4)).isoformat(),
                            total_invoice.quantize(Q('0.00001'))))

sql.append(insert('phc.bo', ['bostamp','ndos','nmdos','boano','obrano','no','estab','nome','dataobra','etotaldeb','etotal','fechada'], orders))
sql.append(insert('phc.bo2', ['bostamp','anulado'], order2))
sql.append(insert('phc.bo3', ['bostamp'], order3))
sql.append(insert('phc.bi', ['bistamp','bostamp','ref','design','qtt','qtt2','epu','ettdeb','tabiva','iva','armazem','rescli','emconf','fechada','obistamp'], lines))
sql.append(insert('phc.bi2', ['bistamp'], line2))
sql.append(insert('app.line_prices', ['bistamp','price_origin'], line_prices))
sql.append(insert('app.pick_events', ['bistamp','user_id','delta','created_at'], picks))
sql.append(insert('app.release_events', ['bistamp','user_id','quantity','created_at'], releases))
sql.append(insert('app.order_closures', ['bostamp','user_id','reason','created_at'], closures))
sql.append(insert('phc.ft', ['ftstamp','fno','ndoc','nmdoc','no','fdata','total'], inv_headers))
sql.append(insert('phc.fi', ['fistamp','ftstamp','bistamp','ref','qtt'], inv_lines))
sql.append(insert('app.audit_log', ['user_id','action','entity_type','entity_id','details'], audit))
sql.append('\n'.join(f'UPDATE phc.sa SET rescli = {reservations[ref]} WHERE ref = {quote(ref)} AND armazem = 1;' for ref in stock) + '\n')
sql.append('\n'.join(f'UPDATE phc.st SET qttcli = {reservations[ref]} WHERE ref = {quote(ref)};' for ref in stock) + '\n')
sql.append('COMMIT;\n')

line_map = {row[0]: row for row in lines}
pick_totals = {row[0]: row[2] for row in picks}
release_totals = {row[0]: row[2] for row in releases}
invoice_totals = {}
for row in inv_lines:
    invoice_totals[row[2]] = invoice_totals.get(row[2], Q(0)) + row[4]
for line_id, row in line_map.items():
    ordered, billed = row[4], row[5]
    picked = pick_totals.get(line_id, Q(0))
    released = release_totals.get(line_id, Q(0))
    assert Q(0) <= billed <= released <= picked <= ordered, line_id
    assert billed == invoice_totals.get(line_id, Q(0)), line_id
assert len(orders) == 60 and len(lines) == 180 and len(items) == 48
assert len(inv_headers) == 14 and len(customers) == 24

out.write_text('\n'.join(sql), encoding='utf-8')
print(f'Wrote {out}, orders={len(orders)}, lines={len(lines)}, invoices={len(inv_headers)}, invoice lines={len(inv_lines)}, pick events={len(picks)}')
