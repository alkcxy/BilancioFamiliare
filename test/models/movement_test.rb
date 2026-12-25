require "test_helper"

class MovementTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @type = types(:one)
    @account = accounts(:one)
    @other = accounts(:two)
  end

  def create_movement(**attrs)
    Movement.create!({
      amount: 10, date: Date.new(2026, 3, 15), user: @user,
      from_account: @account, to_account: @other
    }.merge(attrs))
  end

  test "amount must be positive" do
    m = Movement.new(amount: 0, date: Date.current, user: @user, from_account: @account)
    assert_not m.valid?
    assert m.errors[:amount].any?
  end

  test "date and user are required" do
    m = Movement.new(amount: 10, from_account: @account)
    assert_not m.valid?
    assert m.errors[:date].any?
    assert m.errors[:user_id].any?
  end

  test "at least one side or a category is required" do
    m = Movement.new(amount: 10, date: Date.current, user: @user)
    assert_not m.valid?
    assert m.errors[:base].any?
  end

  test "both sides null with a category and a sign is valid (legacy orphan operation)" do
    m = Movement.new(amount: 10, date: Date.current, user: @user, type: @type, sign: "-")
    assert m.valid?, m.errors.full_messages.to_sentence
  end

  test "orphan movement without sign is invalid" do
    m = Movement.new(amount: 10, date: Date.current, user: @user, type: @type)
    assert_not m.valid?
    assert m.errors[:sign].any?
  end

  test "sign must not be set when an account is present" do
    m = Movement.new(amount: 10, date: Date.current, user: @user, from_account: @account, sign: "-")
    assert_not m.valid?
    assert m.errors[:sign].any?
  end

  test "from and to accounts must differ" do
    m = Movement.new(amount: 10, date: Date.current, user: @user, from_account: @account, to_account: @account)
    assert_not m.valid?
    assert m.errors[:to_account_id].any?
  end

  test "outgoing movement cannot drive the from account balance below zero" do
    small = Account.create!(name: "Conto piccolo", opening_balance: 5, opening_date: Date.new(2015, 1, 1))
    m = Movement.new(amount: 10, date: Date.new(2026, 3, 15), user: @user, from_account: small, to_account: @other)
    assert_not m.valid?
    assert m.errors[:from_account_id].any?

    m.amount = 5
    assert m.valid?, m.errors.full_messages.to_sentence
  end

  test "outgoing movement is allowed on accounts that allow negative balances" do
    negative = Account.create!(name: "Conto negativo", opening_balance: 0, opening_date: Date.new(2015, 1, 1), allow_negative: true)
    m = Movement.new(amount: 10, date: Date.new(2026, 3, 15), user: @user, from_account: negative, to_account: @other)
    assert m.valid?, m.errors.full_messages.to_sentence
  end

  test "account must be open at the movement date on create" do
    young = Account.create!(name: "Conto giovane", opening_balance: 100, opening_date: Date.new(2026, 1, 1))
    m = Movement.new(amount: 10, date: Date.new(2025, 12, 31), user: @user, from_account: young, to_account: @other)
    assert_not m.valid?
    assert m.errors[:base].any?
  end

  test "legacy movement dated before the opening date stays updatable" do
    young = Account.create!(name: "Conto giovane due", opening_balance: 100, opening_date: Date.new(2026, 1, 1))
    m = Movement.new(amount: 10, date: Date.new(2025, 12, 31), user: @user, from_account: young, to_account: @other)
    m.save!(validate: false)
    assert m.update(note: "correzione storica")
  end

  test "kind derivation" do
    transfer = create_movement
    assert transfer.transfer?
    assert_not transfer.operation?
    assert_not transfer.adjustment?

    outgoing = create_movement(to_account: nil, type: @type)
    assert outgoing.operation?
    assert_not outgoing.transfer?
    assert_not outgoing.adjustment?

    incoming = create_movement(from_account: nil, to_account: @other, type: @type)
    assert incoming.operation?

    adjustment = create_movement(to_account: nil, type: nil)
    assert adjustment.adjustment?
    assert_not adjustment.operation?

    orphan = create_movement(from_account: nil, to_account: nil, type: @type, sign: "-")
    assert orphan.operation?
    assert_not orphan.adjustment?
  end

  test "year month and day are derived from date on save" do
    m = create_movement(date: Date.new(2026, 3, 15))
    assert_equal [2026, 3, 15], [m.year, m.month, m.day]
  end

  test "realized movements link to their source movement" do
    master = create_movement
    child = create_movement(source_movement: master, from_account: nil, to_account: @other, type: @type)
    assert_equal [child], master.realized_movements.to_a
    master.destroy
    assert_nil child.reload.source_movement_id
  end

  test "balance_for returns the opening balance before the opening date" do
    assert_equal 100_000.0, Movement.balance_for(@account, Date.new(2014, 6, 1))
  end

  test "balance_for sums incoming and outgoing within the opening window" do
    create_movement(amount: 100, from_account: nil, to_account: @account, type: @type)
    create_movement(amount: 30, from_account: @account, to_account: nil, type: nil)
    # dated before the opening date: must be ignored (legacy row, saved without validations)
    legacy = Movement.new(amount: 999, date: Date.new(2014, 12, 31), user: @user, from_account: nil, to_account: @account, type: @type)
    legacy.save!(validate: false)

    assert_equal 100_070.0, Movement.balance_for(@account, Date.new(2026, 12, 31))
  end

  test "balance_for can exclude a movement" do
    incoming = create_movement(amount: 100, from_account: nil, to_account: @account, type: @type)
    create_movement(amount: 30, from_account: @account, to_account: nil, type: nil)

    assert_equal 99_970.0, Movement.balance_for(@account, Date.new(2026, 12, 31), except_movement_id: incoming.id)
  end

  test "movements table structure matches the plan" do
    conn = ActiveRecord::Base.connection
    cols = conn.columns(:movements).index_by(&:name)
    assert cols["from_account_id"].null
    assert cols["to_account_id"].null
    assert cols["type_id"].null
    assert_not cols["user_id"].null
    assert_not cols["amount"].null
    assert_not cols["date"].null
    assert_equal 12, cols["amount"].precision
    assert_equal 2, cols["amount"].scale
    indexes = conn.indexes(:movements)
    assert(indexes.any? { |i| i.columns == ["date"] })
    assert(indexes.any? { |i| i.columns == %w[source_movement_id date] && i.unique })
  end

  test "foreign keys reject orphan references" do
    conn = ActiveRecord::Base.connection
    insert = lambda do |from:, to:, type:, user:|
      conn.execute(<<~SQL)
        INSERT INTO movements (from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, created_at, updated_at)
        VALUES (#{from}, #{to}, #{type}, #{user}, 10, '2026-03-15', 2026, 3, 15, NOW(), NOW())
      SQL
    end
    valid = { from: "NULL", to: "NULL", type: @type.id, user: @user.id }
    assert_raises(ActiveRecord::InvalidForeignKey) { insert.call(**valid.merge(type: 999_999)) }
    assert_raises(ActiveRecord::InvalidForeignKey) { insert.call(**valid.merge(user: 999_999)) }
    assert_raises(ActiveRecord::InvalidForeignKey) { insert.call(**valid.merge(from: 999_999)) }
    assert_raises(ActiveRecord::InvalidForeignKey) { insert.call(**valid.merge(to: 999_999)) }
  end

  test "direction follows the statistics precedence" do
    broker = Account.create!(name: "Broker", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 1000)
    second_broker = Account.create!(name: "Broker 2", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 0)

    # internal: both sides spendable
    assert_equal "internal", create_movement.direction
    # invested: money leaves the spendable perimeter toward an investment account
    assert_equal "invested", create_movement(to_account: broker).direction
    # cost: money leaves toward the external world (no to side)
    assert_equal "cost", create_movement(to_account: nil).direction
    # disinvested: money comes back from an investment account
    assert_equal "disinvested", create_movement(from_account: broker).direction
    # internal: both sides are investment accounts
    assert_equal "internal", create_movement(from_account: broker, to_account: second_broker).direction
    # income: money comes from the external world (no from side)
    assert_equal "income", create_movement(from_account: nil).direction
    # orphan: the stored sign decides
    assert_equal "cost", create_movement(from_account: nil, to_account: nil, sign: "-").direction
    assert_equal "income", create_movement(from_account: nil, to_account: nil, sign: "+").direction
  end

  test "signed_amount derives from the direction" do
    broker = Account.create!(name: "Broker", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 0)

    assert_equal 50.0, Movement.signed_amount(create_movement(amount: 50, to_account: broker))
    assert_equal(-50.0, Movement.signed_amount(create_movement(amount: 50, from_account: broker)))
    assert_equal 0.0, Movement.signed_amount(create_movement(amount: 50))
    assert_equal 50.0, Movement.signed_amount(create_movement(amount: 50, from_account: nil, to_account: nil, sign: "-"))
  end
end
