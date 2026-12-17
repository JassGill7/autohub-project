# AutoHub

Full-stack used-car marketplace built from the provided MySQL schema, procedures and seed data.

## Run

1. Load the database in order:
   ```powershell
   mysql -u root -p < database/schema.sql
   mysql -u root -p autohub < database/seed.sql
   mysql -u root -p autohub < database/procedures.sql
   ```
   Create the `autohub_dev` account with `password@123` and grant it access to `autohub`.

2. Start the Java API:
   ```powershell
   cd backend
   .\apache-maven-3.9.9\bin\mvn.cmd package
   java -jar target\autohub-backend-1.0.0.jar
   ```
   The API listens at `http://localhost:8080`.

3. Start the React UI:
   ```powershell
   cd frontend
   npm install
   npm run dev
   ```
   Vite serves the UI at `http://localhost:5173`.

### Updating an existing database

If browsing configuration cars reports that the procedure call has 7 parameters
but the database procedure has 6, refresh the stored procedures from the repository
root:

```powershell
cmd /c "mysql -u root -p autohub < database\procedures.sql"
```

This re-runnable script recreates database routines, views, and triggers. Do not
rerun `schema.sql` or `seed.sql` just to resolve a procedure-parameter mismatch.

## Backend structure

- `Main` and `HttpServer` start the HTTP server; `api.ApiHandler` handles API routes, authentication checks and HTTP responses.
- `dao.Database` owns JDBC connection and SQL error mapping; `dao.AutoHubDao` contains shared query and result-mapping helpers.
- `service.SessionManager` manages in-memory sessions. Dealership creation is an example of the newer layered path: API DTO → `DealershipService` → `DealershipRepository` → JDBC implementation, with a transaction boundary.
- `domain` contains typed role and dealership-status values.
- `util` contains JSON and password-hashing helpers; `exception.ApiException` represents API errors.

Most business workflows remain implemented by the existing MySQL stored procedures. Other routes still use their existing implementation; this incremental refactor preserves the dealership-creation API while moving its SQL and transaction out of `ApiHandler`.

## Backend tests

Run unit tests with:

```powershell
cd backend
.\apache-maven-3.9.9\bin\mvn.cmd test
```

The MySQL dealership integration test is opt-in. Point it at a disposable database initialized with `database/schema.sql`; it creates and removes uniquely named rows:

```powershell
$env:AUTOHUB_RUN_MYSQL_INTEGRATION_TESTS = "true"
$env:AUTOHUB_TEST_JDBC_URL = "jdbc:mysql://localhost:3306/autohub_test"
$env:AUTOHUB_TEST_DB_USER = "your_test_user"
$env:AUTOHUB_TEST_DB_PASSWORD = "your_test_password"
.\apache-maven-3.9.9\bin\mvn.cmd -Dtest=JdbcDealershipRepositoryIntegrationTest test
```

## Seed logins

- Admin: `admin@autohub.local` / `Admin@123`
- Dealer: `dealer1@apexmotors.in` / `Demo@123`
- Customer: `aarav.sharma@example.com` / `Demo@123`

## Validation

```powershell
cd backend
.\apache-maven-3.9.9\bin\mvn.cmd -q clean verify

cd ..\frontend
npm test
npm run build
```
