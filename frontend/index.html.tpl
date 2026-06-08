<!DOCTYPE html>
<html>
<head>
  <title>EduShare</title>
</head>
<body>
  <h1>EduShare Courses</h1>

  <button onclick="loadCourses()">Load Courses</button>

  <ul id="list"></ul>

  <script>
    async function loadCourses() {
      const API_URL = "/api";

      const res = await fetch(API_URL + "/courses");
      const data = await res.json();

      document.getElementById("list").innerHTML =
        data.map(c => "<li>" + c.name + "</li>").join("");
    }
  </script>

</body>
</html>