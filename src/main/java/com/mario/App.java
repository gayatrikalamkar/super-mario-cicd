package com.mario;

/** Placeholder module so Maven, SonarQube and Trivy have real code to build and analyse. */
public final class App {

    private App() {
    }

    public static String banner() {
        return "Super Mario Bros - CI/CD with GitHub Actions + ArgoCD";
    }

    public static void main(String[] args) {
        System.out.println(banner());
    }
}
/**EOF */