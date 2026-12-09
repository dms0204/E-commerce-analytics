# 🛒 Amazon Sale Analysis

This is an end-to-end data analyst portfolio project based on an E-commerce sales dataset from [Kaggle](https://www.kaggle.com/datasets/thedevastator/unlock-profits-with-e-commerce-sales-data), featuring order-level records of an Indian fashion retailer selling on Amazon - one of India's largest online marketplaces.

# 🛠️ How to run/use this project

## 1. Clone the repository

```bash
git clone https://github.com/dms0204/E-commerce-analytics.git
cd E-commerce-analytics
```

## 2. Set up the environment

```bash
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
```

Create a MySQL database `ecommerce`, then copy `.env.example` to `.env` and fill in your MySQL credentials.

## 3. Open notebooks/amazon-sale-report.ipynb

This file contains:

- Data overview
- Data cleaning
- Load data into MySQL

## 4. Open sql/amazon-sale-report.sql

Run the `v_sales` view first. This file contains:

- Data check
- Revenue trends
- Product performance
- Order cancellations and returns
- Fulfilment efficiency

## 5. Open dashboard/amazon-sale-report.pbix

Interactive Power BI dashboard of sales performance, connected to the `v_sales` view in MySQL.
Requires MySQL Connector/NET 8.0.x (64-bit) to refresh the data.

## 6. Open report/amazon-sale-report.pdf

Summary report of key findings and business recommendations.